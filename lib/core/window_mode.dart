import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 桌面窗口控制桥：小窗模式（独立紧凑窗口）以及最小化 / 最大化 / 关闭。
class NativeWindow {
  static const channelName = 'mhxyhelper/window';
  static const _channel = MethodChannel(channelName);

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  static Future<bool> enterMini({
    required double width,
    required double height,
  }) {
    return _invoke('enterMini', {'width': width, 'height': height});
  }

  static Future<bool> exitMini() => _invoke('exitMini');

  static Future<bool> minimize() => _invoke('minimize');

  static Future<bool> toggleMaximize() => _invoke('toggleMaximize');

  static Future<bool> close() => _invoke('close');

  static Future<bool> _invoke(String method, [Object? arguments]) async {
    if (!supported) return false;
    try {
      final result = await _channel.invokeMethod<bool>(method, arguments);
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
