// WP-11a: the receipt PDF (58 / 80 mm rolls, A4) and printInvoice().
import 'dart:typed_data';

import 'package:dq_staff/src/service_core/pos/printing/invoice_printer_factory.dart';
import 'package:dq_staff/src/service_core/pos/printing/print_settings.dart';
import 'package:dq_staff/src/service_core/pos/printing/receipt_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'receipt_fixtures.dart';

const mm = PdfPageFormat.mm;

/// [templateInvoice] with [n] lines (multi-page A4, long roll).
ReceiptInvoice longInvoice(int n) {
  final l = templateInvoice.lines[1];
  return ReceiptInvoice(
    number: 'C1I/2627/000999',
    docType: ReceiptDocType.inv,
    issuedAt: templateInvoice.issuedAt,
    seller: templateInvoice.seller,
    placeOfSupplyStateCode: '27',
    lines: List.filled(n, l),
    totals: ReceiptTotals(
      grossPaise: l.amountPaise * n,
      discountPaise: 0,
      taxablePaise: l.taxablePaise * n,
      cgstPaise: l.cgstPaise * n,
      sgstPaise: l.sgstPaise * n,
      roundOffPaise: 0,
      grandTotalPaise: l.lineTotalPaise * n,
    ),
    taxSummary: [
      ReceiptTaxRow(
        ratePercent: 5,
        taxablePaise: l.taxablePaise * n,
        cgstPaise: l.cgstPaise * n,
        sgstPaise: l.sgstPaise * n,
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ReceiptFonts fonts;

  setUpAll(() async => fonts = await ReceiptFonts.load());

  Future<List<PdfPageFormat>> pages(ReceiptInvoice inv, PrintFormat f) async {
    final doc = buildReceiptDocument(inv, f, fonts);
    final bytes = await doc.save();
    expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
    return [for (final p in doc.document.pdfPageList.pages) p.pageFormat];
  }

  group('A4 header (B2B fields)', () {
    Map<String, String> meta(ReceiptInvoice inv) => {for (final (k, v) in a4MetaFields(inv)) k: v};

    test('place of supply has the full state name; tax invoice says reverse charge: No', () {
      expect(a4MetaFields(templateInvoice).first, ('Invoice no.', templateInvoice.number));
      expect(meta(templateInvoice), containsPair('Place of supply', '27-Maharashtra'));
      expect(meta(templateInvoice), containsPair('Reverse charge', 'No'));
      expect(meta(b2bInterStateInvoice), containsPair('Place of supply', '29-Karnataka'));
      expect(meta(b2bInterStateInvoice), containsPair('Supply', 'Inter-state (IGST)'));
      expect(meta(b2bInterStateInvoice), containsPair('Reverse charge', 'No'));
    });

    test('reverse charge prints Yes when set; a bill of supply has no reverse-charge line', () {
      final rc = ReceiptInvoice(
        number: templateInvoice.number,
        docType: ReceiptDocType.inv,
        issuedAt: templateInvoice.issuedAt,
        seller: templateInvoice.seller,
        placeOfSupplyStateCode: '26',
        lines: templateInvoice.lines,
        totals: templateInvoice.totals,
        reverseCharge: true,
      );
      expect(meta(rc), containsPair('Reverse charge', 'Yes'));
      expect(meta(rc), containsPair('Place of supply', '26-Dadra and Nagar Haveli and Daman and Diu'));
      expect(a4MetaFields(compositionInvoice).first.$1, 'Bill no.');
      expect(meta(compositionInvoice).containsKey('Reverse charge'), isFalse);
      expect(meta(compositionInvoice), containsPair('Place of supply', '09-Uttar Pradesh'));
    });

    test('the longest state name and the signatory block fit the A4 page', () async {
      final longName = ReceiptInvoice(
        number: templateInvoice.number,
        docType: ReceiptDocType.inv,
        issuedAt: templateInvoice.issuedAt,
        seller: templateInvoice.seller,
        placeOfSupplyStateCode: '26',
        lines: templateInvoice.lines,
        totals: templateInvoice.totals,
        taxSummary: templateInvoice.taxSummary,
      );
      expect(await pages(longName, PrintFormat.a4), hasLength(1));
      expect(a4SignatoryLabel, 'Authorised signatory');
    });
  });

  group('page geometry', () {
    test('80 mm: one page, paper width, height grows with the receipt', () async {
      final p = await pages(templateInvoice, PrintFormat.roll80);
      expect(p, hasLength(1));
      expect(p.single.width, closeTo(80 * mm, 0.01));
      expect(p.single.height, isNot(double.infinity));
      // 30 more lines → at least 30 more rows of ≈ 2.9 mm.
      final short = await pages(longInvoice(1), PrintFormat.roll80);
      final long = await pages(longInvoice(31), PrintFormat.roll80);
      expect(long.single.height - short.single.height, greaterThan(30 * 2.5 * mm));
    });

    test('58 mm: one page, 58 mm wide', () async {
      final p = await pages(templateInvoice, PrintFormat.roll58);
      expect(p.single.width, closeTo(58 * mm, 0.01));
    });

    test('A4: 210 × 297 mm, many lines flow onto more pages', () async {
      final p = await pages(templateInvoice, PrintFormat.a4);
      expect(p, hasLength(1));
      expect(p.single.width, closeTo(PdfPageFormat.a4.width, 0.01));
      expect(p.single.height, closeTo(PdfPageFormat.a4.height, 0.01));
      expect(await pages(longInvoice(80), PrintFormat.a4), hasLength(greaterThan(1)));
    });

    test('Font A: 48 / 32 characters fill the printable width', () {
      expect(rollFontSize(PrintFormat.roll80) * 0.6 * 48, closeTo(72 * mm, 0.01));
      expect(rollFontSize(PrintFormat.roll58) * 0.6 * 32, closeTo(48 * mm, 0.01));
      expect(rollFontSize(PrintFormat.roll80), closeTo(7.09, 0.01));
    });
  });

  test('every fixture builds in every format (no layout overflow)', () async {
    for (final inv in [templateInvoice, duplicateInvoice, b2bInterStateInvoice, compositionInvoice]) {
      for (final f in PrintFormat.values) {
        await pages(inv, f);
      }
    }
  });

  group('printInvoice', () {
    late List<(Uint8List, String, PdfPageFormat)> shown;
    late bool answer;

    PdfInvoicePrinter printer() => PdfInvoicePrinter(
      present: (pdf, name, format) async {
        shown.add((pdf, name, format));
        return answer;
      },
    );

    setUp(() {
      shown = [];
      answer = true;
      SharedPreferences.setMockInitialValues({});
    });

    test('sends the PDF of the saved format (80 mm by default) with its real height', () async {
      expect(await printer().printInvoice(templateInvoice), PrintOutcome.sent);
      final (pdf, name, format) = shown.single;
      expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
      expect(name, 'C1I-2627-000123');
      expect(format.width, closeTo(80 * mm, 0.01));
      expect(format.height, isNot(double.infinity));

      await PrintSettings().setFormat(PrintFormat.a4);
      await printer().printInvoice(templateInvoice);
      expect(shown.last.$3.height, closeTo(PdfPageFormat.a4.height, 0.01));
    });

    test('an explicit format wins; a reprint job is named duplicate', () async {
      await printer().printInvoice(duplicateInvoice, format: PrintFormat.roll58);
      expect(shown.single.$2, 'C1I-2627-000123-duplicate');
      expect(shown.single.$3.width, closeTo(58 * mm, 0.01));
    });

    test('cancel, failure and no platform are reported, never thrown', () async {
      answer = false;
      expect(await printer().printInvoice(templateInvoice), PrintOutcome.cancelled);

      final broken = PdfInvoicePrinter(present: (pdf, name, format) async => throw StateError('no printer'));
      expect(await broken.printInvoice(templateInvoice), PrintOutcome.failed);

      expect(await PdfInvoicePrinter(present: null).printInvoice(templateInvoice), PrintOutcome.unsupported);
    });

    test('the saved format survives (per device)', () async {
      expect(await PrintSettings().format(), PrintFormat.roll80);
      await PrintSettings().setFormat(PrintFormat.roll58);
      expect(await PrintSettings().format(), PrintFormat.roll58);
      SharedPreferences.setMockInitialValues({PrintSettings.key: 'bogus'});
      expect(await PrintSettings().format(), PrintFormat.roll80);
    });

    test('the factory builds a printer', () {
      expect(createInvoicePrinter(), isA<PdfInvoicePrinter>());
    });
  });
}
