// WP-11a: the one call WP-10 makes after an invoice is issued (or for a
// reprint): `printInvoice(invoice)`. R1 builds a PDF and opens the system
// print dialog (12 §1 POS-PRT-001, 19 §11 #10); direct ESC/POS is WP-21.
//
// Printing never blocks the invoice (12 §3): the invoice is already saved.
// On [PrintOutcome.failed] the counter shows "Print failed → Retry / Send
// e-receipt". On [PrintOutcome.sent] WP-10 calls `recordPrint` and passes the
// returned printCount on the next print, so a reprint says DUPLICATE.

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';

import 'print_settings.dart';
import 'receipt_invoice.dart';
import 'receipt_pdf.dart';

export 'receipt_invoice.dart';
export 'receipt_pdf.dart' show PrintFormat;

enum PrintOutcome {
  /// Handed to the print dialog / print service (the browser does not tell
  /// whether paper came out).
  sent,

  /// The user closed the dialog without printing (Android reports this).
  cancelled,

  /// Building or printing failed; the invoice is unaffected.
  failed,

  /// This platform cannot print (tests, unsupported builds).
  unsupported,
}

/// Shows a finished PDF to the platform: the system print dialog.
/// Returns false when the user cancelled.
typedef PdfPresenter = Future<bool> Function(Uint8List pdf, String name, PdfPageFormat format);

abstract class InvoicePrinter {
  /// Prints [invoice] in [format] (default: the format saved on this device).
  Future<PrintOutcome> printInvoice(ReceiptInvoice invoice, {PrintFormat? format});

  /// The receipt PDF without printing (share / download / preview).
  Future<Uint8List> buildPdf(ReceiptInvoice invoice, PrintFormat format);
}

/// Builds the PDF with the bundled fonts and hands it to [present].
class PdfInvoicePrinter implements InvoicePrinter {
  PdfInvoicePrinter({
    required PdfPresenter? present,
    PrintSettings? settings,
    Future<ReceiptFonts> Function()? loadFonts,
  }) : _present = present,
       _settings = settings ?? PrintSettings(),
       _loadFonts = loadFonts ?? ReceiptFonts.load;

  final PdfPresenter? _present;
  final PrintSettings _settings;
  final Future<ReceiptFonts> Function() _loadFonts;

  @override
  Future<Uint8List> buildPdf(ReceiptInvoice invoice, PrintFormat format) async =>
      buildReceiptPdf(invoice, format, await _loadFonts());

  @override
  Future<PrintOutcome> printInvoice(ReceiptInvoice invoice, {PrintFormat? format}) async {
    final present = _present;
    if (present == null) return PrintOutcome.unsupported;
    try {
      final f = format ?? await _settings.format();
      final doc = buildReceiptDocument(invoice, f, await _loadFonts());
      final pdf = await doc.save();
      // A roll page grows with the content: hand the dialog the paper width
      // and the real height of this receipt, not an infinite page.
      final pageFormat = doc.document.pdfPageList.pages.first.pageFormat;
      final printed = await present(pdf, _jobName(invoice), pageFormat);
      return printed ? PrintOutcome.sent : PrintOutcome.cancelled;
    } catch (e, s) {
      debugPrint('[DQ-Staff] print ${invoice.number} failed: $e\n$s');
      return PrintOutcome.failed;
    }
  }

  static String _jobName(ReceiptInvoice inv) =>
      '${inv.number.replaceAll('/', '-')}${inv.isDuplicate ? '-duplicate' : ''}';
}
