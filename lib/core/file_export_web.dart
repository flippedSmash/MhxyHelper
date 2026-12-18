import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Triggers a browser download of the generated `.mhxy.json` script file.
String saveScriptFile(String fileName, String content) {
  try {
    final blob = web.Blob(
      <JSAny>[content.toJS].toJS,
      web.BlobPropertyBag(type: 'application/json;charset=utf-8'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName
      ..rel = 'noopener'
      ..style.display = 'none';
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
  } catch (_) {
    // Download blocked; the script still lives in the local script list.
  }
  return '~/Downloads/$fileName';
}

/// Name of the ambient folder shown in the prototype status bar.
String saveScriptFilePath(String fileName) => '~/MhxyHelper/scripts/$fileName';
