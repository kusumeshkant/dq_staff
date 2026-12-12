// Android / iOS (and desktop builds): the OS print service through the
// `printing` plugin. Android returns false when the user backs out.
import 'package:printing/printing.dart';

import 'invoice_printer.dart';

PdfPresenter? createPlatformPresenter() =>
    (pdf, name, format) => Printing.layoutPdf(name: name, format: format, onLayout: (_) async => pdf);
