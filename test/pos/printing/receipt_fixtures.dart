// Fake invoices for the receipt tests. `templateInvoice` is the example of
// TRD 12 §2 (three 5% lines, CGST 127.99 + SGST 128.01, cash + UPI).
import 'package:dq_staff/src/service_core/pos/printing/receipt_invoice.dart';

const _seller = ReceiptSeller(
  tradeName: 'STORE TRADE NAME',
  legalName: 'Legal Name Pvt Ltd',
  gstin: '27ABCDE1234F1Z5',
  stateCode: '27',
  addressLines: ['Shop 12, Linking Rd, Bandra W, Mumbai 400050'],
);

final templateInvoice = ReceiptInvoice(
  number: 'C1I/2627/000123',
  docType: ReceiptDocType.inv,
  issuedAt: DateTime.utc(2026, 12, 6, 13, 12), // 18:42 IST
  seller: _seller,
  placeOfSupplyStateCode: '27',
  cashierName: 'Ravi',
  counterName: 'C1',
  returnPolicyDays: 7,
  receiptUrl: 'https://r.example/r/k3JdQ9xT2mVb',
  lines: const [
    ReceiptLine(
      name: 'Linen shirt',
      size: 'L',
      color: 'Blue',
      hsn: '6205',
      qty: 1,
      unitPricePaise: 279900,
      lineDiscountPaise: 42000,
      lineTotalPaise: 237900,
      ratePercent: 5,
      taxablePaise: 226571,
      cgstPaise: 5664,
      sgstPaise: 5665,
    ),
    ReceiptLine(
      name: 'Chino 32 Khaki',
      hsn: '6203',
      qty: 2,
      unitPricePaise: 129900,
      lineTotalPaise: 259800,
      ratePercent: 5,
      taxablePaise: 247429,
      cgstPaise: 6185,
      sgstPaise: 6186,
    ),
    ReceiptLine(
      name: 'Socks 3-pack',
      hsn: '6115',
      qty: 1,
      unitPricePaise: 39900,
      lineTotalPaise: 39900,
      ratePercent: 5,
      taxablePaise: 38000,
      cgstPaise: 950,
      sgstPaise: 950,
    ),
  ],
  totals: const ReceiptTotals(
    grossPaise: 579600,
    discountPaise: 42000,
    taxablePaise: 512000,
    cgstPaise: 12799,
    sgstPaise: 12801,
    roundOffPaise: 0,
    grandTotalPaise: 537600,
    paidPaise: 537600,
  ),
  taxSummary: const [ReceiptTaxRow(ratePercent: 5, taxablePaise: 512000, cgstPaise: 12799, sgstPaise: 12801)],
  payments: const [
    ReceiptPayment(method: 'CASH', amountPaise: 200000, tenderedPaise: 250000, changePaise: 50000),
    ReceiptPayment(method: 'UPI_DYNAMIC', amountPaise: 337600, reference: '452112348890'),
  ],
);

/// The same invoice printed a second time.
final duplicateInvoice = ReceiptInvoice(
  number: templateInvoice.number,
  docType: templateInvoice.docType,
  issuedAt: templateInvoice.issuedAt,
  seller: templateInvoice.seller,
  placeOfSupplyStateCode: templateInvoice.placeOfSupplyStateCode,
  cashierName: templateInvoice.cashierName,
  counterName: templateInvoice.counterName,
  returnPolicyDays: templateInvoice.returnPolicyDays,
  receiptUrl: templateInvoice.receiptUrl,
  lines: templateInvoice.lines,
  totals: templateInvoice.totals,
  taxSummary: templateInvoice.taxSummary,
  payments: templateInvoice.payments,
  printCount: 1,
);

/// B2B to Karnataka (IGST), two rates, cess, a bill discount, a long name,
/// an 8-digit HSN, a lakh-sized line, khata balance.
final b2bInterStateInvoice = ReceiptInvoice(
  number: 'C2I/2627/004512',
  docType: ReceiptDocType.inv,
  issuedAt: DateTime.utc(2026, 12, 11, 4, 5), // 09:35 IST
  seller: const ReceiptSeller(
    tradeName: 'Brand Factory Outlet Linking Road',
    legalName: 'Very Long Retail Company Name Private Limited',
    gstin: '27ABCDE1234F1Z5',
    stateCode: '27',
    addressLines: ['Shop 12, Linking Rd, Bandra W', 'Mumbai 400050'],
    phone: '022 4000 1234',
  ),
  customer: const ReceiptCustomer(
    name: 'Acme Uniforms LLP',
    gstin: '29AAACA1234B1Z9',
    address: '42, 3rd Cross, Indiranagar, Bengaluru 560038',
    phoneMasked: '98XXXXXX21',
  ),
  placeOfSupplyStateCode: '29',
  cashierName: 'Anjali',
  counterName: 'C2',
  returnPolicyDays: 0,
  footer: 'Thank you for shopping with us!',
  lines: const [
    ReceiptLine(
      name: 'Corporate blazer wool blend charcoal',
      size: '40',
      hsn: '62033100',
      qty: 50,
      unitPricePaise: 449900,
      lineTotalPaise: 21370250,
      billDiscountSharePaise: 1124750,
      ratePercent: 12,
      taxablePaise: 19080580,
      igstPaise: 2289670,
    ),
    ReceiptLine(
      name: 'Cola 300 ml',
      hsn: '22021010',
      qty: 10,
      unitPricePaise: 4000,
      lineTotalPaise: 38000,
      billDiscountSharePaise: 2000,
      ratePercent: 28,
      taxablePaise: 27143,
      igstPaise: 7600,
      cessPaise: 3257,
    ),
  ],
  totals: const ReceiptTotals(
    grossPaise: 22535000,
    discountPaise: 1126750,
    taxablePaise: 19107723,
    igstPaise: 2297270,
    cessPaise: 3257,
    roundOffPaise: -50,
    grandTotalPaise: 21408200,
    paidPaise: 11408200,
    balanceDuePaise: 10000000,
  ),
  taxSummary: const [
    ReceiptTaxRow(ratePercent: 12, taxablePaise: 19080580, igstPaise: 2289670),
    ReceiptTaxRow(ratePercent: 28, taxablePaise: 27143, igstPaise: 7600, cessPaise: 3257),
  ],
  payments: const [
    ReceiptPayment(method: 'CARD_EDC', amountPaise: 11408200, reference: '889102'),
    ReceiptPayment(method: 'KHATA', amountPaise: 10000000),
  ],
);

/// Composition dealer: bill of supply, no GST table.
final compositionInvoice = ReceiptInvoice(
  number: 'C1B/2627/000007',
  docType: ReceiptDocType.bos,
  issuedAt: DateTime.utc(2026, 12, 12, 18, 30), // 00:00 IST next day
  seller: const ReceiptSeller(
    tradeName: 'Sharma Kirana',
    legalName: 'Ramesh Sharma',
    gstin: '09ABCPS1234K1Z2',
    stateCode: '09',
    addressLines: ['12 Hazratganj, Lucknow 226001'],
    composition: true,
  ),
  placeOfSupplyStateCode: '09',
  cashierName: 'Ramesh',
  lines: const [
    ReceiptLine(
      name: 'Basmati rice 5 kg',
      qty: 1,
      uom: 'BAG',
      unitPricePaise: 64500,
      lineTotalPaise: 64500,
      ratePercent: 0,
      taxablePaise: 64500,
    ),
  ],
  totals: const ReceiptTotals(
    grossPaise: 64500,
    discountPaise: 0,
    taxablePaise: 64500,
    roundOffPaise: 0,
    grandTotalPaise: 64500,
    paidPaise: 64500,
  ),
  payments: const [ReceiptPayment(method: 'UPI_STATIC', amountPaise: 64500, reference: 'T2612121830')],
);
