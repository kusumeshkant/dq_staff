// WP-11a: the receipt as fixed-width rows (12 §2). 80 mm = 48 columns,
// 58 mm = 32 columns (Font A). The roll PDF draws exactly these rows in a
// monospaced font, and WP-21 will send the same rows as ESC/POS, so the
// paper never differs between the two paths (12 §3, one ReceiptModel).
import 'package:dq_pos_core/money.dart' show formatInr;

import 'receipt_invoice.dart';

enum ReceiptAlign { left, center }

enum ReceiptRowKind { text, barcode, qr }

/// One printed row. Left rows are padded to the full width; centred rows
/// carry the bare text. Large rows (the shop name) are double width, so they
/// hold half the columns.
class ReceiptRow {
  const ReceiptRow(
    this.text, {
    this.align = ReceiptAlign.left,
    this.bold = false,
    this.large = false,
    this.kind = ReceiptRowKind.text,
  });

  const ReceiptRow.code(this.kind, this.text) : align = ReceiptAlign.center, bold = false, large = false;

  final String text;
  final ReceiptAlign align;
  final bool bold;
  final bool large;
  final ReceiptRowKind kind;
}

/// GST state code → short name for "Place: 27-MH".
const gstStateShort = <String, String>{
  '01': 'JK', '02': 'HP', '03': 'PB', '04': 'CH', '05': 'UK', '06': 'HR', '07': 'DL', //
  '08': 'RJ', '09': 'UP', '10': 'BR', '11': 'SK', '12': 'AR', '13': 'NL', '14': 'MN',
  '15': 'MZ', '16': 'TR', '17': 'ML', '18': 'AS', '19': 'WB', '20': 'JH', '21': 'OD',
  '22': 'CG', '23': 'MP', '24': 'GJ', '26': 'DNHDD', '27': 'MH', '29': 'KA', '30': 'GA',
  '31': 'LD', '32': 'KL', '33': 'TN', '34': 'PY', '35': 'AN', '36': 'TS', '37': 'AP',
  '38': 'LA', '97': 'OT',
};

String placeOfSupply(String code) {
  final short = gstStateShort[code];
  return short == null ? code : '$code-$short';
}

/// GST state code → state / UT name as in the GST state code list, for the
/// A4 invoice's "Place of supply: 29-Karnataka".
const gstStateName = <String, String>{
  '01': 'Jammu and Kashmir', '02': 'Himachal Pradesh', '03': 'Punjab', '04': 'Chandigarh', //
  '05': 'Uttarakhand', '06': 'Haryana', '07': 'Delhi', '08': 'Rajasthan', '09': 'Uttar Pradesh',
  '10': 'Bihar', '11': 'Sikkim', '12': 'Arunachal Pradesh', '13': 'Nagaland', '14': 'Manipur',
  '15': 'Mizoram', '16': 'Tripura', '17': 'Meghalaya', '18': 'Assam', '19': 'West Bengal',
  '20': 'Jharkhand', '21': 'Odisha', '22': 'Chhattisgarh', '23': 'Madhya Pradesh', '24': 'Gujarat',
  '26': 'Dadra and Nagar Haveli and Daman and Diu', '27': 'Maharashtra', '29': 'Karnataka',
  '30': 'Goa', '31': 'Lakshadweep', '32': 'Kerala', '33': 'Tamil Nadu', '34': 'Puducherry',
  '35': 'Andaman and Nicobar Islands', '36': 'Telangana', '37': 'Andhra Pradesh', '38': 'Ladakh',
  '97': 'Other Territory',
};

/// "29" → "29-Karnataka" (unknown codes print as given).
String placeOfSupplyFull(String code) {
  final name = gstStateName[code];
  return name == null ? code : '$code-$name';
}

/// Rupees without the sign, Indian grouping: 279900 → "2,799.00".
String money(int paise) => formatInr(paise, symbol: false);

/// 5.0 → "5%", 12.5 → "12.5%", 0.25 → "0.25%".
String ratePercent(double rate) {
  var s = rate.toStringAsFixed(2);
  s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return '$s%';
}

/// "4521367788890" → "4521XXXXX8890". Short references print as given.
String maskReference(String ref) {
  final r = ref.trim();
  if (r.length < 8) return r;
  return '${r.substring(0, 4)}${'X' * (r.length - 8)}${r.substring(r.length - 4)}';
}

/// dd-MM-yyyy HH:mm in IST (UTC+05:30, no daylight saving).
String istDateTime(DateTime t) {
  final ist = t.toUtc().add(const Duration(hours: 5, minutes: 30));
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(ist.day)}-${two(ist.month)}-${ist.year} ${two(ist.hour)}:${two(ist.minute)}';
}

const _paymentLabels = <String, String>{
  'CASH': 'Cash',
  'UPI_DYNAMIC': 'UPI',
  'UPI_STATIC': 'UPI',
  'CARD_EDC': 'Card',
  'RAZORPAY_ONLINE': 'Online',
  'STORE_CREDIT': 'Store credit',
  'KHATA': 'Khata',
  'LOYALTY': 'Points',
};

String paymentLabel(String method) => _paymentLabels[method] ?? method;

/// Words wrapped to [width]; a word longer than the width is cut.
List<String> wrapText(String text, int width, {int indent = 0}) {
  final out = <String>[];
  var line = '';
  final pad = ' ' * indent;
  for (var word in text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    while (true) {
      final prefix = out.isEmpty && line.isEmpty ? '' : (line.isEmpty ? pad : '$line ');
      if ((prefix + word).length <= width) {
        line = prefix + word;
        break;
      }
      if (line.isNotEmpty) {
        out.add(line);
        line = '';
        continue;
      }
      // The word alone does not fit: cut it.
      final room = width - prefix.length;
      out.add(prefix + word.substring(0, room));
      word = word.substring(room);
    }
  }
  if (line.isNotEmpty) out.add(line);
  return out;
}

class ReceiptLayout {
  ReceiptLayout._(this.inv, this.cols);

  /// The receipt of [inv] at [cols] columns (48 for 80 mm, 32 for 58 mm).
  static List<ReceiptRow> build(ReceiptInvoice inv, int cols) {
    final layout = ReceiptLayout._(inv, cols).._build();
    return List.unmodifiable(layout._rows);
  }

  /// The rows as plain text, one row per line (goldens, debugging).
  static String toText(List<ReceiptRow> rows, int cols) {
    final b = StringBuffer();
    for (final r in rows) {
      final text = switch (r.kind) {
        ReceiptRowKind.text => r.text,
        ReceiptRowKind.barcode => '[BARCODE: ${r.text}]',
        ReceiptRowKind.qr => '[QR: ${r.text}]',
      };
      final line = r.align == ReceiptAlign.center ? _center(text, cols) : text;
      b.writeln(line.trimRight());
    }
    return b.toString();
  }

  static String _center(String text, int cols) {
    if (text.length >= cols) return text;
    return ' ' * ((cols - text.length) ~/ 2) + text;
  }

  final ReceiptInvoice inv;
  final int cols;
  final _rows = <ReceiptRow>[];

  bool get _wide => cols >= 48;

  void _text(String s, {bool bold = false}) => _rows.add(ReceiptRow(s, bold: bold));

  void _centered(String s, {bool bold = false, bool large = false}) {
    for (final line in wrapText(s, large ? cols ~/ 2 : cols)) {
      _rows.add(ReceiptRow(line, align: ReceiptAlign.center, bold: bold, large: large));
    }
  }

  void _rule() => _text('-' * cols);

  /// Left and right on one row; on two rows when they do not fit.
  void _lr(String left, String right, {bool bold = false}) {
    if (left.length + 1 + right.length <= cols) {
      _text(left + ' ' * (cols - left.length - right.length) + right, bold: bold);
    } else {
      if (left.length <= cols) {
        _text(left, bold: bold);
      } else {
        for (final l in wrapText(left, cols, indent: 2)) {
          _text(l, bold: bold);
        }
      }
      _text(right.padLeft(cols), bold: bold);
    }
  }

  /// Items joined by [sep] while they fit, then a new row.
  void _pack(List<String> items, {String sep = '    '}) {
    var line = '';
    for (final item in items) {
      if (line.isEmpty) {
        line = item;
      } else if ((line + sep + item).length <= cols) {
        line = line + sep + item;
      } else {
        _text(line);
        line = item;
      }
    }
    if (line.isNotEmpty) _text(line);
  }

  void _build() {
    final s = inv.seller;
    if (inv.cancelled) _centered('*** CANCELLED ***', bold: true);
    if (inv.isDuplicate) _centered('*** DUPLICATE ***', bold: true);

    _centered(s.tradeName, bold: true, large: true);
    final gstin = s.gstin == null || s.gstin!.isEmpty ? null : 'GSTIN ${s.gstin}';
    final legal = gstin == null ? s.legalName : '${s.legalName} · $gstin';
    if (legal.length <= cols) {
      _centered(legal);
    } else {
      _centered(s.legalName);
      if (gstin != null) _centered(gstin);
    }
    for (final a in s.addressLines) {
      _centered(a);
    }
    if (s.phone != null && s.phone!.isNotEmpty) _centered('Ph: ${s.phone}');
    _centered(inv.docType == ReceiptDocType.inv ? 'TAX INVOICE' : 'BILL OF SUPPLY', bold: true);

    _lr('${inv.docType == ReceiptDocType.inv ? 'Inv' : 'Bill'}: ${inv.number}', istDateTime(inv.issuedAt));
    _pack([
      if (inv.cashierName != null && inv.cashierName!.isNotEmpty) 'Cashier: ${inv.cashierName}',
      if (inv.counterName != null && inv.counterName!.isNotEmpty) 'Counter: ${inv.counterName}',
      'Place: ${placeOfSupply(inv.placeOfSupplyStateCode)}',
    ]);

    final c = inv.customer;
    if (c != null && !c.isEmpty) {
      if (c.name != null && c.name!.isNotEmpty) wrapText('Bill to: ${c.name}', cols, indent: 2).forEach(_text);
      if (c.gstin != null && c.gstin!.isNotEmpty) _text('GSTIN: ${c.gstin}');
      if (c.address != null && c.address!.isNotEmpty) wrapText(c.address!, cols).forEach(_text);
      if (c.phoneMasked != null && c.phoneMasked!.isNotEmpty) _text('Ph: ${c.phoneMasked}');
    }

    _rule();
    _items();
    _rule();
    _totals();
    _payments();
    _rule();
    _footer();
  }

  // ── Items ────────────────────────────────────────────────────────────────

  static const _qtyW = 4, _rateW = 10, _amtW = 10;

  int get _hsnW {
    final longest = inv.lines.fold<int>(3, (m, l) => (l.hsn ?? '').length > m ? (l.hsn ?? '').length : m);
    return longest + 1;
  }

  int get _nameW => cols - _hsnW - _qtyW - _rateW - _amtW;

  void _items() {
    if (_wide) {
      _text(
        'Item'.padRight(_nameW) +
            'HSN'.padLeft(_hsnW) +
            'Qty'.padLeft(_qtyW) +
            'Rate'.padLeft(_rateW) +
            'Amount'.padLeft(_amtW),
      );
    }
    for (final l in inv.lines) {
      final qty = '${l.qty}';
      final rate = money(l.unitPricePaise);
      final amount = money(l.amountPaise);
      final hsn = l.hsn ?? '';
      final fits =
          l.description.length <= _nameW - 1 &&
          qty.length <= _qtyW - 1 &&
          rate.length <= _rateW - 1 &&
          amount.length <= _amtW - 1;
      if (_wide && fits) {
        _text(
          l.description.padRight(_nameW) +
              hsn.padLeft(_hsnW) +
              qty.padLeft(_qtyW) +
              rate.padLeft(_rateW) +
              amount.padLeft(_amtW),
        );
      } else {
        // 58 mm, or a long name / big number: name on its own rows.
        wrapText(l.description, cols, indent: 2).forEach(_text);
        final detail = '  ${hsn.isEmpty ? '' : '$hsn  '}$qty x $rate';
        _lr(detail, amount);
      }
      if (l.lineDiscountPaise > 0) _lr('  Discount', money(-l.lineDiscountPaise));
    }
  }

  // ── Totals and GST ───────────────────────────────────────────────────────

  void _totals() {
    final t = inv.totals;
    final lineDiscounts = inv.lines.fold<int>(0, (n, l) => n + l.lineDiscountPaise);
    final billDiscount = t.discountPaise - lineDiscounts;
    if (billDiscount > 0) _lr('Bill discount', money(-billDiscount));
    _lr('Items: ${inv.itemCount}', 'Total  ${money(t.subtotalPaise)}');

    if (inv.docType == ReceiptDocType.inv && inv.taxSummary.isNotEmpty) _gstTable();

    _lr('Round-off', money(t.roundOffPaise));
    _lr('NET PAYABLE', formatInr(t.grandTotalPaise), bold: true);
  }

  void _gstTable() {
    final inter = inv.interState;
    final hasCess = inv.taxSummary.any((r) => r.cessPaise > 0);
    // Column widths: rate, taxable, then each tax column.
    // 80 mm: 6 + 12 + 3 × 10 = 48 (CGST, SGST, Cess). 58 mm: 5 + 11 + 2 × 8.
    // A row whose numbers do not fit is printed as label / value rows.
    final rateW = _wide ? 6 : 5;
    final taxW = _wide ? 10 : 8;
    final taxableW = _wide ? 12 : cols - rateW - 2 * taxW;
    final heads = [
      'GST',
      'Taxable',
      if (inter) 'IGST' else ...['CGST', 'SGST'],
      if (hasCess && _wide) 'Cess',
    ];
    final widths = [rateW, taxableW, ...List.filled(heads.length - 2, taxW)];

    String row(List<String> cells) {
      final b = StringBuffer(cells.first.padRight(widths.first));
      for (var i = 1; i < cells.length; i++) {
        b.write(cells[i].padLeft(widths[i]));
      }
      return b.toString();
    }

    bool fits(List<String> cells) {
      for (var i = 0; i < cells.length; i++) {
        if (cells[i].length > widths[i] - (i == 0 ? 0 : 1)) return false;
      }
      return true;
    }

    void emit(String label, ReceiptTaxRow r) {
      final cells = [
        label,
        money(r.taxablePaise),
        if (inter) money(r.igstPaise) else ...[money(r.cgstPaise), money(r.sgstPaise)],
        if (hasCess && _wide) money(r.cessPaise),
      ];
      if (fits(cells)) {
        _text(row(cells));
      } else {
        _text(label);
        for (var i = 1; i < cells.length; i++) {
          _lr('  ${heads[i]}', cells[i]);
        }
      }
      if (hasCess && !_wide && r.cessPaise > 0) _lr('  Cess', money(r.cessPaise));
    }

    _text(row(heads));
    for (final r in inv.taxSummary) {
      emit(ratePercent(r.ratePercent), r);
    }
    if (inv.taxSummary.length > 1) {
      final t = inv.totals;
      emit(
        'Total',
        ReceiptTaxRow(
          ratePercent: 0,
          taxablePaise: t.taxablePaise,
          cgstPaise: t.cgstPaise,
          sgstPaise: t.sgstPaise,
          igstPaise: t.igstPaise,
          cessPaise: t.cessPaise,
        ),
      );
    }
  }

  // ── Payments ─────────────────────────────────────────────────────────────

  void _payments() {
    for (final p in inv.payments) {
      final label = paymentLabel(p.method);
      final parts = ['${label.padRight(4)} ${money(p.amountPaise)}'];
      if (p.tenderedPaise != null && p.tenderedPaise! > 0) {
        final change = p.changePaise ?? 0;
        parts.add('(tendered ${money(p.tenderedPaise!)}, change ${money(change)})');
      }
      if (p.reference != null && p.reference!.trim().isNotEmpty) {
        final refLabel = p.method.startsWith('UPI') ? 'UTR' : 'Ref';
        parts.add(' $refLabel ${maskReference(p.reference!)}');
      }
      final text = parts.join(' ');
      // Wrapping collapses spaces, so only long rows are wrapped.
      if (text.length <= cols) {
        _text(text);
      } else {
        wrapText(text, cols, indent: 2).forEach(_text);
      }
    }
    if (inv.totals.balanceDuePaise > 0) {
      _lr('Balance due (khata)', money(inv.totals.balanceDuePaise), bold: true);
    }
  }

  // ── Footer ───────────────────────────────────────────────────────────────

  void _footer() {
    if (inv.docType == ReceiptDocType.bos && inv.seller.composition) {
      wrapText('Composition taxable person, not eligible to collect tax on supplies.', cols).forEach(_text);
    }
    final days = inv.returnPolicyDays;
    final doc = inv.docType == ReceiptDocType.inv ? 'invoice' : 'bill';
    wrapText(
      [
        'MRP inclusive of all taxes.',
        if (days != null && days > 0) 'Exchange within $days days with this bill.',
        'Computer-generated $doc.',
      ].join(' '),
      cols,
    ).forEach(_text);
    if (inv.footer != null && inv.footer!.trim().isNotEmpty) {
      for (final line in wrapText(inv.footer!, cols)) {
        _rows.add(ReceiptRow(line, align: ReceiptAlign.center));
      }
    }
    // Barcode of the number for returns lookup (POS-PRT-003); QR of the
    // e-receipt link when there is one (POS-PRT-005).
    _rows.add(ReceiptRow.code(ReceiptRowKind.barcode, inv.number));
    if (inv.receiptUrl != null && inv.receiptUrl!.isNotEmpty) {
      _rows.add(ReceiptRow.code(ReceiptRowKind.qr, inv.receiptUrl!));
    }
  }
}
