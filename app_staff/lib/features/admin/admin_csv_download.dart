import 'admin_csv_download_stub.dart'
    if (dart.library.html) 'admin_csv_download_web.dart';

/// Downloads the CSV in a web build and throws in the VM/test build.
Future<void> saveCsv({required String fileName, required String csv}) {
  return downloadCsv(fileName: fileName, csv: csv);
}
