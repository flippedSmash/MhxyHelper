import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef SystemComboListener = void Function(String combo);

/// 桌面原生壳的系统组合键桥：
/// macOS 的 ⌘ + Tab、⌘ + 空格 由系统（Dock / Spotlight）先行消费，
/// Windows 的 Win 组合键、Alt + Tab 由系统外壳消费，不会进入 Flutter 的按键事件管线，
/// 原生侧用只读监听在录制期间回传。
class SystemKeyBridge {
  static const channelName = 'mhxyhelper/system_keys';
  static const _channel = MethodChannel(channelName);

  static SystemComboListener? _listener;
  static bool _handlerInstalled = false;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.windows);

  static void listen(SystemComboListener listener) {
    _listener = listener;
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'combo') {
        final combo = call.arguments;
        if (combo is String && combo.isNotEmpty) _listener?.call(combo);
      }
      return null;
    });
  }

  static void removeListener(SystemComboListener listener) {
    if (identical(_listener, listener)) _listener = null;
  }

  /// 开始/结束录制时调用；返回原生监听是否可用（无原生桥或未授权输入监控时为 false）。
  static Future<bool> setActive(bool active) async {
    if (!supported) return false;
    try {
      final ready = await _channel.invokeMethod<bool>('setActive', active);
      return ready ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
