import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/state.dart';
import 'utils.dart';

/// 桌面原生输入注入桥：执行脚本时把录制的步骤交给原生侧真实回放。
/// macOS 使用 CGEvent，需要用户在「系统设置 → 隐私与安全性 → 设备控制和数据访问」中授权；
/// Windows（10 及以上）使用 SendInput，无需额外授权。
class NativePlayback {
  static const channelName = 'mhxyhelper/playback';
  static const _channel = MethodChannel(channelName);

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.windows);

  /// 检查（必要时弹出系统授权提示）输入注入权限；原生桥不存在时返回 null，表示保持界面演示。
  static Future<bool?> requestAccess() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<bool>('requestAccess');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 把完整计划（步骤 + 每步起始偏移）交给原生按真实时间轴派发。
  static Future<bool> play(PlaybackInfo info) async {
    if (!supported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('play', {
        'steps': [for (final step in info.steps) step.toExportJson()],
        'offsets': stepStartOffsets(info.steps),
        'totalMs': info.totalMs,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 取消原生侧尚未执行的步骤。
  static Future<void> stop() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // 无原生桥（Web / 测试环境）时无需处理。
    } on PlatformException {
      // 停止失败不影响界面状态。
    }
  }
}
