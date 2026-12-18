import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'quiz_ocr.dart';

/// 屏幕上可被截屏的桌面窗口。
@immutable
class DesktopWindow {
  final int id;
  final String title;
  final String owner;
  final int width;
  final int height;

  const DesktopWindow({
    required this.id,
    required this.title,
    required this.owner,
    required this.width,
    required this.height,
  });

  String get displayTitle {
    final trimmed = title.trim();
    return trimmed.isEmpty ? '未命名窗口' : trimmed;
  }

  String get resolutionLabel => width > 0 && height > 0 ? '$width × $height' : '';

  factory DesktopWindow.fromMap(Map<Object?, Object?> map) {
    return DesktopWindow(
      id: (map['id'] as num?)?.toInt() ?? 0,
      title: (map['title'] as String?) ?? '',
      owner: (map['owner'] as String?) ?? '',
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 桌面原生窗口截屏 + OCR 桥（通道：`mhxyhelper/autosearch`）。
/// macOS 使用 Vision，截屏需要用户在「系统设置 → 隐私与安全性 → 屏幕录制」中授权；
/// Windows（10 及以上）使用 Windows.Media.Ocr，无需额外授权。
class WindowOcr {
  static const channelName = 'mhxyhelper/autosearch';
  static const _channel = MethodChannel(channelName);

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.windows);

  /// 检查屏幕录制权限；未授权时会触发系统授权提示。
  static Future<bool> requestAccess() async {
    if (!supported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('requestAccess');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 打开「系统设置 → 隐私与安全性 → 屏幕录制」。
  static Future<void> openSettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on MissingPluginException {
      // 无原生桥（Web / 测试环境）时忽略。
    } on PlatformException {
      // 打开设置失败不影响界面状态。
    }
  }

  /// 列出屏幕上的普通窗口（按从前到后排序）。
  static Future<List<DesktopWindow>> listWindows() async {
    if (!supported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('listWindows');
      if (raw == null) return const [];
      return [
        for (final item in raw)
          if (item is Map) DesktopWindow.fromMap(Map<Object?, Object?>.from(item)),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// 截取指定窗口并做 OCR，返回识别到的文字行；失败（无权限、窗口不存在等）返回 null。
  static Future<OcrSnapshot?> captureAndRecognize(int windowId) async {
    if (!supported) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>('ocrWindow', {'windowId': windowId});
      if (raw is! Map) return null;
      final map = Map<Object?, Object?>.from(raw);
      final lines = <OcrLine>[];
      final rawLines = map['lines'];
      if (rawLines is List) {
        for (final line in rawLines) {
          if (line is! Map) continue;
          final m = Map<Object?, Object?>.from(line);
          final text = (m['text'] as String? ?? '').trim();
          if (text.isEmpty) continue;
          lines.add(OcrLine(
            text,
            x: (m['x'] as num?)?.toDouble() ?? 0,
            y: (m['y'] as num?)?.toDouble() ?? 0,
            width: (m['w'] as num?)?.toDouble() ?? 0,
            height: (m['h'] as num?)?.toDouble() ?? 0,
          ));
        }
      }
      return OcrSnapshot(
        width: (map['width'] as num?)?.toInt() ?? 0,
        height: (map['height'] as num?)?.toInt() ?? 0,
        lines: lines,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
