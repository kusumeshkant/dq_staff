// WP-11a: the receipt as a PDF (R1 prints it through the system print
// dialog, 19 §11 #10). Rolls (58 / 80 mm) draw the fixed-width rows of
// ReceiptLayout in a monospaced font sized so the row fills the printable
// width, exactly like Font A on a thermal head. A4 is a tax-invoice page
// built from the same ReceiptInvoice.
import 'dart:typed_data';

import 'package:dq_pos_core/money.dart' show formatInr;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'receipt_invoice.dart';
import 'receipt_layout.dart';

enum PrintFormat {
  roll58(58, 48, 32),
  roll80(80, 72, 48),
  a4(210, 180, 0);

  const PrintFormat(this.paperMm, this.printableMm, this.columns);

  /// Paper width.
  final double paperMm;

  /// Width the head can print (thermal) or inside the margins (A4).
  final double printableMm;

  /// Characters per row at Font A (rolls only).
  final int columns;

  bool get isRoll => this != a4;

  static PrintFormat fromName(String? name) =>
      PrintFormat.values.firstWhere((f) => f.name == name, orElse: () => PrintFormat.roll80);
}

/// The four bundled fonts (Noto, SIL OFL 1.1, subset to Latin + ₹).
class ReceiptFonts {
  const ReceiptFonts({required this.mono, required this.monoBold, required this.sans, required this.sansBold});

  final pw.Font mono;
  final pw.Font monoBold;
  final pw.Font sans;
  final pw.Font sansBold;

  static const _dir = 'assets/pos/fonts';
  static Future<ReceiptFonts>? _cache;

  /// Loaded once from the app bundle.
  static Future<ReceiptFonts> load() => _cache ??= () async {
    Future<pw.Font> font(String name) async => pw.Font.ttf(await rootBundle.load('$_dir/$name.ttf'));
    return ReceiptFonts(
      mono: await font('NotoSansMono-Regular'),
      monoBold: await font('NotoSansMono-Bold'),
      sans: await font('NotoSans-Regular'),
      sansBold: await font('NotoSans-Bold'),
    );
  }();
}

/// A style that sets every font slot: BarcodeWidget otherwise keeps its
/// built-in Courier (no ₹, embedded as an extra font) in the unset slots.
pw.TextStyle _allSlots(pw.Font regular, pw.Font bold, double size) => pw.TextStyle(
  font: regular,
  fontNormal: regular,
  fontBold: bold,
  fontItalic: regular,
  fontBoldItalic: bold,
  fontSize: size,
);

/// Noto Sans Mono: every glyph advances 600 / 1000 em.
const _monoAdvance = 0.6;
const _nbsp = ' ';

/// The page format of a roll: paper width, height grown to the content,
/// margins centring the printable width.
PdfPageFormat rollPageFormat(PrintFormat f) {
  final side = (f.paperMm - f.printableMm) / 2 * PdfPageFormat.mm;
  return PdfPageFormat(
    f.paperMm * PdfPageFormat.mm,
    double.infinity,
    marginLeft: side,
    marginRight: side,
    marginTop: 3 * PdfPageFormat.mm,
    marginBottom: 6 * PdfPageFormat.mm, // room for the cutter
  );
}

/// Font size at which [PrintFormat.columns] monospaced characters fill the
/// printable width (80 mm: 72 mm / 48 = 1.5 mm per character, ≈ 7.1 pt).
double rollFontSize(PrintFormat f) => f.printableMm * PdfPageFormat.mm / f.columns / _monoAdvance;

/// The receipt of [inv] as PDF bytes.
Future<Uint8List> buildReceiptPdf(ReceiptInvoice inv, PrintFormat format, ReceiptFonts fonts) {
  return buildReceiptDocument(inv, format, fonts).save();
}

pw.Document buildReceiptDocument(ReceiptInvoice inv, PrintFormat format, ReceiptFonts fonts) {
  final doc = pw.Document(
    title: '${inv.docType == ReceiptDocType.inv ? 'Invoice' : 'Bill'} ${inv.number}',
    author: inv.seller.legalName,
    creator: 'DQ Staff',
  );
  if (format.isRoll) {
    doc.addPage(_rollPage(inv, format, fonts));
  } else {
    doc.addPage(_a4Page(inv, fonts));
  }
  return doc;
}

// ── Rolls ──────────────────────────────────────────────────────────────────

pw.Page _rollPage(ReceiptInvoice inv, PrintFormat format, ReceiptFonts fonts) {
  final size = rollFontSize(format);
  final printable = format.printableMm * PdfPageFormat.mm;
  final rows = ReceiptLayout.build(inv, format.columns);

  pw.Widget row(ReceiptRow r) {
    switch (r.kind) {
      case ReceiptRowKind.barcode:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.BarcodeWidget(
            barcode: pw.Barcode.code128(),
            data: r.text,
            width: printable * 0.9,
            height: 12 * PdfPageFormat.mm,
            drawText: true,
            textPadding: 1.5,
            textStyle: _allSlots(fonts.mono, fonts.monoBold, size),
          ),
        );
      case ReceiptRowKind.qr:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            drawText: false, // else BarcodeWidget embeds Courier
            data: r.text,
            width: 26 * PdfPageFormat.mm,
            height: 26 * PdfPageFormat.mm,
          ),
        );
      case ReceiptRowKind.text:
        // Non-breaking spaces keep the columns: nothing may wrap or collapse.
        return pw.Text(
          r.text.replaceAll(' ', _nbsp),
          maxLines: 1,
          softWrap: false,
          textAlign: r.align == ReceiptAlign.center ? pw.TextAlign.center : pw.TextAlign.left,
          style: pw.TextStyle(
            font: r.bold || r.large ? fonts.monoBold : fonts.mono,
            fontSize: r.large ? size * 2 : size,
            lineSpacing: 0,
            height: 1.15,
          ),
        );
    }
  }

  return pw.Page(
    pageFormat: rollPageFormat(format),
    build: (context) => pw.SizedBox(
      width: printable,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          for (final r in rows)
            r.align == ReceiptAlign.center || r.kind != ReceiptRowKind.text ? pw.Center(child: row(r)) : row(r),
        ],
      ),
    ),
  );
}

// ── A4 ─────────────────────────────────────────────────────────────────────

/// The label/value pairs in the A4 header box, in print order. Place of
/// supply carries the full state name ("29-Karnataka"); a tax invoice also
/// states reverse charge (Rule 46(p)).
List<(String, String)> a4MetaFields(ReceiptInvoice inv) {
  final isInv = inv.docType == ReceiptDocType.inv;
  return [
    (isInv ? 'Invoice no.' : 'Bill no.', inv.number),
    ('Date', istDateTime(inv.issuedAt)),
    ('Place of supply', placeOfSupplyFull(inv.placeOfSupplyStateCode)),
    ('Supply', inv.interState ? 'Inter-state (IGST)' : 'Intra-state'),
    if (isInv) ('Reverse charge', inv.reverseCharge ? 'Yes' : 'No'),
    if (inv.cashierName != null) ('Cashier', inv.cashierName!),
    if (inv.counterName != null) ('Counter', inv.counterName!),
  ];
}

/// Signature block under the A4 invoice (Rule 46(q) / 49).
const a4SignatoryLabel = 'Authorised signatory';

pw.MultiPage _a4Page(ReceiptInvoice inv, ReceiptFonts fonts) {
  final isInv = inv.docType == ReceiptDocType.inv;
  final inter = inv.interState;
  final hasCess = inv.taxSummary.any((t) => t.cessPaise > 0) || inv.lines.any((l) => l.cessPaise > 0);
  final s = inv.seller;
  final base = pw.TextStyle(font: fonts.sans, fontSize: 8.5);
  final bold = pw.TextStyle(font: fonts.sansBold, fontSize: 8.5);
  final grey = PdfColor.fromInt(0xFF5B6B7C);
  final line = PdfColor.fromInt(0xFFB8C2CC);

  // A long value (e.g. "26-Dadra and Nagar Haveli and Daman and Diu") wraps
  // inside its column instead of overflowing it.
  pw.Widget kv(String k, String v, {bool strong = false}) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(k, style: strong ? bold : base),
      pw.SizedBox(width: 6),
      pw.Expanded(
        child: pw.Text(v, style: strong ? bold : base, textAlign: pw.TextAlign.right),
      ),
    ],
  );

  final banner = [if (inv.cancelled) 'CANCELLED', if (inv.isDuplicate) 'DUPLICATE'].join(' · ');

  final itemHeaders = [
    '#',
    'Description',
    'HSN',
    'Qty',
    'Rate',
    'Disc.',
    if (isInv) ...[
      'Taxable',
      'GST %',
      if (inter) 'IGST' else ...['CGST', 'SGST'],
      if (hasCess) 'Cess',
    ],
    'Amount',
  ];
  final itemRows = [
    for (final (i, l) in inv.lines.indexed)
      [
        '${i + 1}',
        l.description,
        l.hsn ?? '',
        '${l.qty}${l.uom == null || l.uom!.isEmpty ? '' : ' ${l.uom}'}',
        money(l.unitPricePaise),
        money(l.lineDiscountPaise + l.billDiscountSharePaise),
        if (isInv) ...[
          money(l.taxablePaise),
          ratePercent(l.ratePercent),
          if (inter) money(l.igstPaise) else ...[money(l.cgstPaise), money(l.sgstPaise)],
          if (hasCess) money(l.cessPaise),
        ],
        money(l.lineTotalPaise),
      ],
  ];

  final taxHeaders = [
    'GST rate',
    'Taxable',
    if (inter) 'IGST' else ...['CGST', 'SGST'],
    if (hasCess) 'Cess',
    'Total tax',
  ];
  final taxRows = [
    for (final t in inv.taxSummary)
      [
        ratePercent(t.ratePercent),
        money(t.taxablePaise),
        if (inter) money(t.igstPaise) else ...[money(t.cgstPaise), money(t.sgstPaise)],
        if (hasCess) money(t.cessPaise),
        money(t.cgstPaise + t.sgstPaise + t.igstPaise + t.cessPaise),
      ],
  ];

  pw.Widget table(List<String> headers, List<List<String>> rows, {int textColumn = -1}) => pw.TableHelper.fromTextArray(
    headers: headers,
    data: rows,
    border: pw.TableBorder(horizontalInside: pw.BorderSide(color: line, width: 0.4)),
    headerStyle: bold.copyWith(color: PdfColors.white),
    headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0D1B2A)),
    cellStyle: base,
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2.5),
    cellAlignment: pw.Alignment.centerRight,
    headerAlignment: pw.Alignment.centerRight,
    cellAlignments: {0: pw.Alignment.centerLeft, if (textColumn >= 0) textColumn: pw.Alignment.centerLeft},
    headerAlignments: {0: pw.Alignment.centerLeft, if (textColumn >= 0) textColumn: pw.Alignment.centerLeft},
    // Numbers take their natural width (never wrapped mid-number); the
    // description takes the rest.
    columnWidths: {if (textColumn >= 0) textColumn: const pw.FlexColumnWidth(1)},
    defaultColumnWidth: const pw.IntrinsicColumnWidth(),
  );

  final t = inv.totals;
  final lineDiscounts = inv.lines.fold<int>(0, (n, l) => n + l.lineDiscountPaise);
  final docWord = isInv ? 'invoice' : 'bill';

  return pw.MultiPage(
    pageFormat: PdfPageFormat.a4.copyWith(
      marginLeft: 15 * PdfPageFormat.mm,
      marginRight: 15 * PdfPageFormat.mm,
      marginTop: 12 * PdfPageFormat.mm,
      marginBottom: 12 * PdfPageFormat.mm,
    ),
    theme: pw.ThemeData.withFont(base: fonts.sans, bold: fonts.sansBold),
    footer: (context) => pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text('${inv.number} · Computer-generated $docWord', style: base.copyWith(color: grey, fontSize: 7)),
        pw.Text('Page ${context.pageNumber} of ${context.pagesCount}', style: base.copyWith(color: grey, fontSize: 7)),
      ],
    ),
    build: (context) => [
      if (banner.isNotEmpty)
        pw.Container(
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.all(4),
          margin: const pw.EdgeInsets.only(bottom: 6),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
          child: pw.Text(banner, style: bold.copyWith(fontSize: 14, letterSpacing: 3)),
        ),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(s.tradeName, style: bold.copyWith(fontSize: 15)),
                pw.Text(s.legalName, style: bold),
                for (final a in s.addressLines) pw.Text(a, style: base),
                if (s.gstin != null && s.gstin!.isNotEmpty) pw.Text('GSTIN ${s.gstin}', style: bold),
                if (s.phone != null && s.phone!.isNotEmpty) pw.Text('Ph: ${s.phone}', style: base),
              ],
            ),
          ),
          pw.SizedBox(
            width: 70 * PdfPageFormat.mm,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Text(
                  isInv ? 'TAX INVOICE' : 'BILL OF SUPPLY',
                  style: bold.copyWith(fontSize: 13),
                  textAlign: pw.TextAlign.right,
                ),
                pw.SizedBox(height: 4),
                for (final (i, (k, v)) in a4MetaFields(inv).indexed) kv(k, v, strong: i == 0),
              ],
            ),
          ),
        ],
      ),
      if (inv.customer != null && !inv.customer!.isEmpty) ...[
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: line, width: 0.6)),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Bill to', style: base.copyWith(color: grey)),
              if (inv.customer!.name != null) pw.Text(inv.customer!.name!, style: bold),
              if (inv.customer!.address != null) pw.Text(inv.customer!.address!, style: base),
              if (inv.customer!.gstin != null) pw.Text('GSTIN ${inv.customer!.gstin}', style: base),
              if (inv.customer!.phoneMasked != null) pw.Text('Ph: ${inv.customer!.phoneMasked}', style: base),
            ],
          ),
        ),
      ],
      pw.SizedBox(height: 10),
      table(itemHeaders, itemRows, textColumn: 1),
      pw.SizedBox(height: 8),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: isInv && taxRows.isNotEmpty
                ? pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('GST summary', style: bold),
                      pw.SizedBox(height: 3),
                      table(taxHeaders, taxRows),
                    ],
                  )
                : pw.SizedBox(),
          ),
          pw.SizedBox(width: 12),
          pw.SizedBox(
            width: 65 * PdfPageFormat.mm,
            child: pw.Column(
              children: [
                kv('Gross', money(t.grossPaise)),
                if (lineDiscounts > 0) kv('Item discounts', money(-lineDiscounts)),
                if (t.discountPaise - lineDiscounts > 0) kv('Bill discount', money(-(t.discountPaise - lineDiscounts))),
                if (isInv) ...[
                  kv('Taxable value', money(t.taxablePaise)),
                  if (inter)
                    kv('IGST', money(t.igstPaise))
                  else ...[
                    kv('CGST', money(t.cgstPaise)),
                    kv('SGST', money(t.sgstPaise)),
                  ],
                  if (t.cessPaise > 0) kv('Cess', money(t.cessPaise)),
                ],
                kv('Round-off', money(t.roundOffPaise)),
                pw.Divider(color: line, thickness: 0.6),
                kv('Total', formatInr(t.grandTotalPaise), strong: true),
                for (final p in inv.payments)
                  kv(
                    '${paymentLabel(p.method)}${p.reference == null || p.reference!.isEmpty ? '' : ' (${p.method.startsWith('UPI') ? 'UTR' : 'Ref'} ${maskReference(p.reference!)})'}',
                    money(p.amountPaise),
                  ),
                if (t.balanceDuePaise > 0) kv('Balance due (khata)', money(t.balanceDuePaise), strong: true),
              ],
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 12),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (!isInv && s.composition)
                  pw.Text('Composition taxable person, not eligible to collect tax on supplies.', style: bold),
                pw.Text(
                  [
                    'MRP inclusive of all taxes.',
                    if (inv.returnPolicyDays != null && inv.returnPolicyDays! > 0)
                      'Exchange within ${inv.returnPolicyDays} days with this bill.',
                    'Computer-generated $docWord.',
                  ].join(' '),
                  style: base,
                ),
                if (inv.footer != null && inv.footer!.trim().isNotEmpty) pw.Text(inv.footer!, style: base),
              ],
            ),
          ),
          pw.SizedBox(width: 12),
          pw.SizedBox(
            width: 65 * PdfPageFormat.mm,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('For ${s.legalName}', style: bold, textAlign: pw.TextAlign.right),
                pw.SizedBox(height: 14 * PdfPageFormat.mm), // room to sign / stamp
                pw.Container(
                  width: 50 * PdfPageFormat.mm,
                  decoration: pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(color: grey, width: 0.6)),
                  ),
                  padding: const pw.EdgeInsets.only(top: 2),
                  alignment: pw.Alignment.centerRight,
                  child: pw.Text(a4SignatoryLabel, style: base),
                ),
              ],
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 10),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.BarcodeWidget(
            barcode: pw.Barcode.code128(),
            data: inv.number,
            width: 60 * PdfPageFormat.mm,
            height: 12 * PdfPageFormat.mm,
            textStyle: _allSlots(fonts.sans, fonts.sansBold, 8.5),
            textPadding: 1.5,
          ),
          pw.Spacer(),
          if (inv.receiptUrl != null && inv.receiptUrl!.isNotEmpty)
            pw.Column(
              children: [
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  drawText: false, // else BarcodeWidget embeds Courier
                  data: inv.receiptUrl!,
                  width: 24 * PdfPageFormat.mm,
                  height: 24 * PdfPageFormat.mm,
                ),
                pw.Text('e-receipt', style: base.copyWith(color: grey, fontSize: 7)),
              ],
            ),
        ],
      ),
    ],
  );
}
