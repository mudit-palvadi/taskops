import 'qr_sheet_data.dart';
import 'qr_sheet_print_stub.dart'
    if (dart.library.js_interop) 'qr_sheet_print_web.dart'
    as impl;

/// Opens a clean print sheet with one QR code per site. Throws when the
/// current platform or the browser cannot print.
Future<void> printQrSheet(List<QrSheetItem> items) => impl.printQrSheet(items);
