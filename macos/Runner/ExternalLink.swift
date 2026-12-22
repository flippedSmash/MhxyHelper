import AppKit
import FlutterMacOS

/// Opens external http(s) links in the user's default browser for the
/// `mhxyhelper/url` channel.
final class ExternalLink {
  private static let channelName = "mhxyhelper/url"

  private var channel: FlutterMethodChannel?

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "open",
            let rawURL = call.arguments as? String,
            let url = URL(string: rawURL),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https" else {
        result(FlutterError(code: "invalid_url", message: "Only http and https URLs are supported.", details: nil))
        return
      }
      result(NSWorkspace.shared.open(url))
    }
    self.channel = channel
  }
}
