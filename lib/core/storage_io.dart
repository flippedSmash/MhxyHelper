import 'dart:io';

class ScriptStorage {
  static const _legacyKey = 'mhxyhelper.prototype.v1';

  File _file(String key) {
    final String home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
    final safeKey = key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final fileName = key == _legacyKey || safeKey.isEmpty ? 'scripts.json' : '$safeKey.json';
    return File('$home${Platform.pathSeparator}.mhxyhelper${Platform.pathSeparator}$fileName');
  }

  String? read(String key) {
    try {
      final file = _file(key);
      return file.existsSync() ? file.readAsStringSync() : null;
    } catch (_) {
      return null;
    }
  }

  void write(String key, String value) {
    try {
      final file = _file(key);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(value);
    } catch (_) {
      // Ignore persistence failures in the prototype.
    }
  }
}
