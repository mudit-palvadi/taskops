import 'dart:convert';

import 'admin_csv_download_stub.dart'
    if (dart.library.html) 'admin_csv_download_web.dart';

/// Downloads the CSV in a web build and throws in the VM/test build.
Future<void> saveCsv({required String fileName, required String csv}) {
  return downloadCsv(fileName: fileName, csv: csv);
}

/// Downloads a pretty-printed JSON archive in a web build.
Future<void> saveJson({
  required String fileName,
  required Map<String, dynamic> json,
}) {
  return downloadCsv(
    fileName: fileName,
    csv: const JsonEncoder.withIndent('  ').convert(json),
    mimeType: 'application/json',
  );
}
