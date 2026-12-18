import 'package:web/web.dart' as web;

class ScriptStorage {
  String? read(String key) {
    try {
      return web.window.localStorage.getItem(key);
    } catch (_) {
      return null;
    }
  }

  void write(String key, String value) {
    try {
      web.window.localStorage.setItem(key, value);
    } catch (_) {
      // Storage may be unavailable (private mode / quota); prototype keeps running in memory.
    }
  }
}
