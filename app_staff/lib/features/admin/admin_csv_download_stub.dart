/// Non-web fallback. Staff runs as a web app, but Flutter tests and analyzer
/// run on the VM, so the download helper must exist there too.
Future<void> downloadCsv({
  required String fileName,
  required String csv,
  String mimeType = 'text/csv',
}) async {
  throw UnsupportedError('Downloads are only available in the web build.');
}
