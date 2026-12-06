import 'dart:convert';
import 'dart:js_interop';

import 'package:qr_flutter/qr_flutter.dart';
import 'package:web/web.dart' as web;

import 'qr_sheet_data.dart';

/// Renders the QR codes to PNG, opens a printable page in a new tab, and
/// starts the browser print dialog once the images are in place.
Future<void> printQrSheet(List<QrSheetItem> items) async {
  if (items.isEmpty) return;

  // Open the tab synchronously while the tap is still a user gesture; the
  // awaits below would otherwise let a popup blocker drop it.
  final window = web.window.open('', '_blank');
  if (window == null) {
    throw StateError('The browser blocked the print window.');
  }

  final cards = StringBuffer();
  for (final item in items) {
    final painter = QrPainter(
      data: item.data,
      version: QrVersions.auto,
      gapless: true,
    );
    final bytes = await painter.toImageData(720);
    if (bytes == null) continue;
    final png = base64Encode(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    cards.write('''
      <section class="card">
        <img src="data:image/png;base64,$png" alt="QR code for ${_escape(item.label)}">
        <h2>${_escape(item.label)}</h2>
        <p>${_escape(item.data)}</p>
      </section>''');
  }

  final html =
      '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <title>Meltdown site QR codes</title>
  <style>
    @page { size: A4; margin: 12mm; }
    * { box-sizing: border-box; }
    body { margin: 0; font-family: system-ui, sans-serif; color: #111; background: #fff; }
    h1 { font-size: 18px; margin: 0 0 8mm; }
    .sheet { display: grid; grid-template-columns: 1fr 1fr; gap: 10mm; }
    .card { border: 1px solid #ddd; border-radius: 4mm; padding: 8mm; text-align: center; break-inside: avoid; }
    img { width: 70mm; height: 70mm; image-rendering: pixelated; }
    h2 { font-size: 16px; margin: 6mm 0 2mm; }
    p { margin: 0; font-family: ui-monospace, monospace; font-size: 9px; overflow-wrap: anywhere; }
    @media print { .card { border-color: #999; } }
  </style>
</head>
<body>
  <h1>Meltdown site QR codes</h1>
  <div class="sheet">
    $cards
  </div>
  <script>
    window.addEventListener('load', function () {
      setTimeout(function () { window.print(); }, 250);
    });
  </script>
</body>
</html>
''';

  window.document.open();
  window.document.write(html.toJS);
  window.document.close();
}

String _escape(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
