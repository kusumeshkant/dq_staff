// WP-11a: receipt rows (12 §2). Goldens are plain text under goldens/, one
// per fixture and width; `flutter test --update-goldens` rewrites them.
import 'dart:io';

import 'package:dq_staff/src/service_core/pos/printing/receipt_invoice.dart';
import 'package:dq_staff/src/service_core/pos/printing/receipt_layout.dart';
import 'package:flutter_test/flutter_test.dart';

import 'receipt_fixtures.dart';

void expectGolden(String name, String actual) {
  final file = File('test/pos/printing/goldens/$name.txt');
  if (autoUpdateGoldenFiles) {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(actual);
    return;
  }
  expect(file.existsSync(), isTrue, reason: 'missing golden ${file.path}: run flutter test --update-goldens');
  // core.autocrlf may check the golden out with CRLF.
  expect(actual, file.readAsStringSync().replaceAll('\r\n', '\n'), reason: 'golden ${file.path}');
}

String render(ReceiptInvoice inv, int cols) => ReceiptLayout.toText(ReceiptLayout.build(inv, cols), cols);

void main() {
  final fixtures = {
    'template': templateInvoice,
    'duplicate': duplicateInvoice,
    'b2b_igst': b2bInterStateInvoice,
    'composition_bos': compositionInvoice,
  };

  group('goldens', () {
    for (final e in fixtures.entries) {
      for (final cols in [48, 32]) {
        test('${e.key} at ${cols == 48 ? 80 : 58} mm', () {
          expectGolden('${e.key}_${cols == 48 ? 80 : 58}mm', render(e.value, cols));
        });
      }
    }
  });

  test('no row is wider than the roll', () {
    for (final inv in fixtures.values) {
      for (final cols in [48, 32]) {
        for (final row in ReceiptLayout.build(inv, cols)) {
          final room = row.large ? cols ~/ 2 : cols;
          if (row.kind == ReceiptRowKind.text) {
            expect(row.text.length, lessThanOrEqualTo(room), reason: '"${row.text}" at $cols columns');
          }
        }
      }
    }
  });

  test('the 80 mm template matches 12 §2 row for row', () {
    final text = render(templateInvoice, 48);
    for (final row in [
      'Inv: C1I/2627/000123            06-12-2026 18:42',
      'Cashier: Ravi    Counter: C1    Place: 27-MH',
      'Linen shirt L Blue',
      '  Discount                               -420.00',
      'Items: 4                         Total  5,376.00',
      '5%        5,120.00    127.99    128.01',
      'Round-off                                   0.00',
      'NET PAYABLE                            ₹5,376.00',
      'Cash 2,000.00 (tendered 2,500.00, change 500.00)',
      'UPI  3,376.00  UTR 4521XXXX8890',
    ]) {
      expect(text, contains(row));
    }
  });

  test('every POS-INV-005 field is printed', () {
    final text = render(b2bInterStateInvoice, 48);
    for (final field in [
      'Very Long Retail Company Name Private Limited', // seller legal name
      'Shop 12, Linking Rd, Bandra W', 'GSTIN 27ABCDE1234F1Z5', // address, GSTIN
      'C2I/2627/004512', '11-12-2026 09:35', // number, date
      'Bill to: Acme Uniforms LLP', 'GSTIN: 29AAACA1234B1Z9', 'Indiranagar', // customer
      '62033100', 'Corporate blazer wool blend', '50 x 4,499.00', // HSN, description, qty, rate
      '1,90,805.80', 'IGST', '22,896.70', // taxable value, IGST
      '₹2,14,082.00', 'Place: 29-KA', 'Computer-generated', // total, place of supply, CA line
    ]) {
      expect(text, contains(field));
    }
  });

  test('DUPLICATE only when printCount > 0', () {
    expect(render(templateInvoice, 48), isNot(contains('DUPLICATE')));
    final dup = render(duplicateInvoice, 48);
    expect(dup.split('\n').first.trim(), '*** DUPLICATE ***');
    expect(render(duplicateInvoice, 32), contains('*** DUPLICATE ***'));
  });

  test('bill of supply: no GST table, composition declaration', () {
    final text = render(compositionInvoice, 32);
    expect(text, contains('BILL OF SUPPLY'));
    expect(text, contains('Bill: C1B/2627/000007'));
    expect(text, isNot(contains('CGST')));
    expect(text, contains('Composition taxable person, not\neligible to collect tax on\nsupplies.'));
    expect(text, contains('Computer-generated bill.'));
  });

  group('helpers', () {
    test('money, rates, references, IST', () {
      expect(money(12345600), '1,23,456.00');
      expect(money(-42000), '-420.00');
      expect([5.0, 12.5, 0.25, 0.0].map(ratePercent), ['5%', '12.5%', '0.25%', '0%']);
      expect(maskReference('452112348890'), '4521XXXX8890');
      expect(maskReference('889102'), '889102');
      expect(istDateTime(DateTime.utc(2026, 12, 12, 18, 30)), '13-12-2026 00:00');
      expect(placeOfSupply('27'), '27-MH');
      expect(placeOfSupply('99'), '99');
      expect(placeOfSupplyFull('29'), '29-Karnataka');
      expect(placeOfSupplyFull('99'), '99');
      expect(gstStateName.keys, unorderedEquals(gstStateShort.keys));
    });

    test('wrapText wraps words, indents follow-on rows, cuts long words', () {
      expect(wrapText('aa bb cc dd', 5), ['aa bb', 'cc dd']);
      expect(wrapText('aa bb cc', 5, indent: 2), ['aa bb', '  cc']);
      expect(wrapText('abcdefghij', 4), ['abcd', 'efgh', 'ij']);
    });
  });
}
