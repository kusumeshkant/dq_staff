// Web / PWA: the `printing` plugin loads the PDF into a hidden iframe and
// calls print() (Chrome / Edge / Firefox / Safari on a desktop: the browser
// print dialog, where the shop picks the receipt printer once). On a phone
// browser it opens the PDF in a new tab instead, printed or shared from
// there. Nothing is fetched from a CDN on this path (pdf.js is only used to
// rasterise, which is not called), so it works from the WP-17 offline shell.
import 'package:printing/printing.dart';

import 'invoice_printer.dart';

PdfPresenter? createPlatformPresenter() =>
    (pdf, name, format) => Printing.layoutPdf(name: name, format: format, onLayout: (_) async => pdf);
