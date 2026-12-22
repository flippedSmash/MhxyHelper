import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ExternalLink {
  static const channelName = 'mhxyhelper/url';
  static const _channel = MethodChannel(channelName);

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.windows);

  static Future<bool> open(Uri uri) async {
    if (!supported) return false;
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    try {
      final opened = await _channel.invokeMethod<bool>('open', uri.toString());
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
