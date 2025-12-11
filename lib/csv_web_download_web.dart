
import 'dart:convert';
import 'dart:typed_data';
import 'package:csv/csv.dart';
import 'package:web/web.dart' as web;
import 'dart:js_interop';

void downloadCSV(List<List<dynamic>> rows) {

  final csv = const ListToCsvConverter().convert(rows);
  final bytes = Uint8List.fromList(utf8.encode(csv));

  final blobParts = <web.BlobPart>[bytes as web.BlobPart].toJS;

  final blob = web.Blob(
    blobParts,
    web.BlobPropertyBag(type: 'text/csv'),
  );

  final url = web.URL.createObjectURL(blob);

  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = 'transactions_report.csv';

  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();

  web.URL.revokeObjectURL(url);
}
