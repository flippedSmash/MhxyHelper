import 'dart:io';

class ScriptStorage {
  File _file() {
    final String home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
    return File('$home${Platform.pathSeparator}.mhxyhelper${Platform.pathSeparator}scripts.json');
  }

  String? read(String key) {
    try {
      final file = _file();
      return file.existsSync() ? file.readAsStringSync() : null;
    } catch (_) {
      return null;
    }
  }

  void write(String key, String value) {
    try {
      final file = _file();
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(value);
    } catch (_) {
      // Ignore persistence failures in the prototype.
    }
  }
}
