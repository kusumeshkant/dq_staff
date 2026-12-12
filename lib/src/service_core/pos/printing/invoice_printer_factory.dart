// Picks the platform presenter at compile time, like dq_app
// service_core/payment (19 §4.2.6).
import 'invoice_printer.dart';
import 'invoice_printer_stub.dart'
    if (dart.library.io) 'invoice_printer_mobile.dart'
    if (dart.library.js_interop) 'invoice_printer_web.dart'
    as platform;

export 'invoice_printer.dart';

/// The printer WP-10 registers: `Get.put<InvoicePrinter>(createInvoicePrinter())`.
InvoicePrinter createInvoicePrinter() => PdfInvoicePrinter(present: platform.createPlatformPresenter());
