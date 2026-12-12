// WP-11a: what a receipt prints. WP-10 maps its Invoice entity (GraphQL
// `Invoice`, 03 §1, plus the seller snapshot and printCount of 02 §2) into
// this; the printing code never calls the API and never computes tax: every
// amount here comes from the server (integer paise).

/// INV = tax invoice, BOS = bill of supply (03 `DocType`).
enum ReceiptDocType { inv, bos }

/// Seller snapshot taken at issue time (POS-INV-006).
class ReceiptSeller {
  const ReceiptSeller({
    required this.tradeName,
    required this.legalName,
    required this.stateCode,
    this.gstin,
    this.addressLines = const [],
    this.phone,
    this.composition = false,
  });

  /// Shop name on the board, printed large at the top.
  final String tradeName;
  final String legalName;
  final String? gstin;

  /// GST state code of the store, two digits ("27").
  final String stateCode;
  final List<String> addressLines;
  final String? phone;

  /// Composition taxable person: the bill of supply then carries the
  /// declaration of CGST rule 46A / 49.
  final bool composition;
}

/// Printed when the bill is B2B or the customer gave details (POS-INV-005).
class ReceiptCustomer {
  const ReceiptCustomer({this.name, this.gstin, this.address, this.phoneMasked});

  final String? name;
  final String? gstin;
  final String? address;

  /// Already masked by the server ("98XXXXXX21"); printed as given.
  final String? phoneMasked;

  bool get isEmpty => [name, gstin, address, phoneMasked].every((v) => v == null || v.trim().isEmpty);
}

class ReceiptLine {
  const ReceiptLine({
    required this.name,
    required this.qty,
    required this.unitPricePaise,
    required this.lineTotalPaise,
    required this.ratePercent,
    required this.taxablePaise,
    this.hsn,
    this.uom,
    this.size,
    this.color,
    this.lineDiscountPaise = 0,
    this.billDiscountSharePaise = 0,
    this.cgstPaise = 0,
    this.sgstPaise = 0,
    this.igstPaise = 0,
    this.cessPaise = 0,
  });

  final String name;
  final String? hsn;
  final int qty;
  final String? uom;
  final String? size;
  final String? color;
  final int unitPricePaise;
  final int lineDiscountPaise;
  final int billDiscountSharePaise;

  /// After all discounts, tax inclusive (tax engine `lineTotalPaise`).
  final int lineTotalPaise;
  final double ratePercent;
  final int taxablePaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;
  final int cessPaise;

  /// Before discounts: qty × unit price.
  int get amountPaise => qty * unitPricePaise;

  /// "Linen shirt L Blue": the name plus size and colour when given.
  String get description => [name, size, color].where((s) => s != null && s.trim().isNotEmpty).join(' ');
}

class ReceiptTotals {
  const ReceiptTotals({
    required this.grossPaise,
    required this.discountPaise,
    required this.taxablePaise,
    required this.roundOffPaise,
    required this.grandTotalPaise,
    this.cgstPaise = 0,
    this.sgstPaise = 0,
    this.igstPaise = 0,
    this.cessPaise = 0,
    this.paidPaise = 0,
    this.balanceDuePaise = 0,
  });

  final int grossPaise;
  final int discountPaise;
  final int taxablePaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;
  final int cessPaise;
  final int roundOffPaise;
  final int grandTotalPaise;
  final int paidPaise;

  /// Left on khata (credit).
  final int balanceDuePaise;

  /// Gross − discounts: the sum of the line totals, before round-off.
  int get subtotalPaise => grossPaise - discountPaise;
}

/// One row of the GST summary (03 `TaxLine`).
class ReceiptTaxRow {
  const ReceiptTaxRow({
    required this.ratePercent,
    required this.taxablePaise,
    this.cgstPaise = 0,
    this.sgstPaise = 0,
    this.igstPaise = 0,
    this.cessPaise = 0,
  });

  final double ratePercent;
  final int taxablePaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;
  final int cessPaise;
}

class ReceiptPayment {
  const ReceiptPayment({
    required this.method,
    required this.amountPaise,
    this.tenderedPaise,
    this.changePaise,
    this.reference,
  });

  /// 03 `PaymentMethod` name: CASH, UPI_DYNAMIC, UPI_STATIC, CARD_EDC,
  /// RAZORPAY_ONLINE, STORE_CREDIT, KHATA, LOYALTY.
  final String method;
  final int amountPaise;
  final int? tenderedPaise;
  final int? changePaise;

  /// UTR / card reference; printed masked (first 4 + last 4).
  final String? reference;
}

class ReceiptInvoice {
  const ReceiptInvoice({
    required this.number,
    required this.docType,
    required this.issuedAt,
    required this.seller,
    required this.placeOfSupplyStateCode,
    required this.lines,
    required this.totals,
    this.taxSummary = const [],
    this.payments = const [],
    this.customer,
    this.cashierName,
    this.counterName,
    this.printCount = 0,
    this.cancelled = false,
    this.receiptUrl,
    this.returnPolicyDays,
    this.footer,
    this.reverseCharge = false,
  });

  final String number;
  final ReceiptDocType docType;

  /// Server time; printed in IST.
  final DateTime issuedAt;
  final ReceiptSeller seller;
  final ReceiptCustomer? customer;
  final String placeOfSupplyStateCode;
  final List<ReceiptLine> lines;
  final ReceiptTotals totals;
  final List<ReceiptTaxRow> taxSummary;
  final List<ReceiptPayment> payments;
  final String? cashierName;
  final String? counterName;

  /// Prints already recorded for this invoice (before this one). Above 0
  /// the receipt says DUPLICATE (POS-PRT-004).
  final int printCount;
  final bool cancelled;

  /// Public e-receipt link (`/r/:token`), printed as a QR when present.
  final String? receiptUrl;
  final int? returnPolicyDays;

  /// Store footer from the GST profile (`invoiceFooter`).
  final String? footer;

  /// Tax payable on reverse charge (Rule 46(p)). Retail sales by the store
  /// are always "No"; the A4 tax invoice prints the line either way.
  final bool reverseCharge;

  bool get isDuplicate => printCount > 0;

  /// IGST is used when the place of supply is another state.
  bool get interState => totals.igstPaise > 0 || taxSummary.any((t) => t.igstPaise > 0);

  int get itemCount => lines.fold(0, (n, l) => n + l.qty);
}
