// WP-11a: the paper this device prints on, chosen once (12 §3 "printer
// chosen once per device and remembered"). WP-10 shows the choice in
// counter settings.
import 'package:shared_preferences/shared_preferences.dart';

import 'receipt_pdf.dart';

class PrintSettings {
  static const key = 'pos.print.format';

  Future<PrintFormat> format() async {
    final prefs = await SharedPreferences.getInstance();
    return PrintFormat.fromName(prefs.getString(key));
  }

  Future<void> setFormat(PrintFormat format) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, format.name);
  }
}
