/// Non-web fallback. Staff runs as a web app, but Flutter tests and analyzer
/// run on the VM, so the download helper must exist there too.
Future<void> downloadCsv({
  required String fileName,
  required String csv,
}) async {
  throw UnsupportedError('CSV downloads are only available in the web build.');
}
