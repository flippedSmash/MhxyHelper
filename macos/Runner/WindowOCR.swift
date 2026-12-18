import Cocoa
import CoreGraphics
import FlutterMacOS
import Vision

/// 自动搜索的原生桥：枚举屏幕窗口、按窗口截屏，再用 Vision 做中英文 OCR。
/// 截屏依赖「屏幕录制」隐私权限（CGPreflightScreenCaptureAccess）。
final class WindowOCR {
  private static let channelName = "mhxyhelper/autosearch"

  private var channel: FlutterMethodChannel?
  private let queue = DispatchQueue(label: "com.mhxyhelper.autosearch.ocr", qos: .userInitiated)

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "requestAccess":
        result(self.requestAccess())
      case "openSettings":
        self.openSettings()
        result(nil)
      case "listWindows":
        result(self.listWindows())
      case "ocrWindow":
        self.ocrWindow(call.arguments, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  private func requestAccess() -> Bool {
    if CGPreflightScreenCaptureAccess() { return true }
    return CGRequestScreenCaptureAccess()
  }

  private func openSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
      NSWorkspace.shared.open(url)
    }
  }

  private func listWindows() -> [[String: Any]] {
    let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
    guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
      return []
    }
    let myPid = ProcessInfo.processInfo.processIdentifier
    var out: [[String: Any]] = []
    for info in list {
      guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
      if let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid == myPid { continue }
      if let alpha = info[kCGWindowAlpha as String] as? Double, alpha <= 0.01 { continue }
      guard let number = info[kCGWindowNumber as String] as? Int else { continue }
      guard let b = info[kCGWindowBounds as String] as? [String: Any],
            let w = (b["Width"] as? NSNumber)?.doubleValue,
            let h = (b["Height"] as? NSNumber)?.doubleValue,
            w >= 160, h >= 120 else { continue }
      let owner = info[kCGWindowOwnerName as String] as? String ?? ""
      let title = info[kCGWindowName as String] as? String ?? ""
      out.append([
        "id": number,
        "owner": owner,
        "title": title,
        "width": Int(w.rounded()),
        "height": Int(h.rounded()),
      ])
    }
    return out
  }

  private static let previewMaxDimension = 640

  private func ocrWindow(_ arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let windowId = (args["windowId"] as? NSNumber)?.uint32Value else {
      result(FlutterError(code: "bad_args", message: "缺少窗口 id", details: nil))
      return
    }
    let needImage = (args["needImage"] as? NSNumber)?.boolValue ?? false
    guard CGPreflightScreenCaptureAccess() else {
      result(FlutterError(code: "no_access", message: "未开启屏幕录制权限", details: nil))
      return
    }
    queue.async {
      guard let image = CGWindowListCreateImage(
        .null,
        .optionIncludingWindow,
        CGWindowID(windowId),
        [.boundsIgnoreFraming, .nominalResolution]
      ) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "capture_failed", message: "无法截取该窗口", details: nil))
        }
        return
      }
      let payload = Self.recognize(image, includeImage: needImage)
      DispatchQueue.main.async {
        result(payload)
      }
    }
  }

  private static func recognize(_ image: CGImage, includeImage: Bool = false) -> [String: Any] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    request.recognitionLanguages = ["zh-Hans", "en-US"]
    request.minimumTextHeight = 0.012
    let handler = VNImageRequestHandler(cgImage: image, options: [:])
    do {
      try handler.perform([request])
    } catch {
      var fallback: [String: Any] = ["width": image.width, "height": image.height, "lines": [] as [[String: Any]]]
      if includeImage, let preview = Self.previewImage(from: image) {
        fallback["image"] = preview
      }
      return fallback
    }
    let observations = request.results ?? []
    var lines: [(text: String, x: Double, y: Double, w: Double, h: Double)] = []
    for observation in observations {
      guard let candidate = observation.topCandidates(1).first else { continue }
      let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
      if text.isEmpty { continue }
      let box = observation.boundingBox  // 归一化坐标，原点在左下角
      lines.append((
        text: text,
        x: Double(box.origin.x),
        y: Double(1.0 - box.origin.y - box.size.height),
        w: Double(box.size.width),
        h: Double(box.size.height)
      ))
    }
    lines.sort { a, b in
      if abs(a.y - b.y) > 0.01 { return a.y < b.y }
      return a.x < b.x
    }
    let payloadLines: [[String: Any]] = lines.map {
      ["text": $0.text, "x": $0.x, "y": $0.y, "w": $0.w, "h": $0.h]
    }
    var payload: [String: Any] = ["width": image.width, "height": image.height, "lines": payloadLines]
    if includeImage, let preview = Self.previewImage(from: image) {
      payload["image"] = preview
    }
    return payload
  }

  /// 将窗口截图缩到最长边 640 像素，输出自上而下的 RGBA 字节供 Flutter 做图标匹配。
  private static func previewImage(from image: CGImage) -> [String: Any]? {
    let width = image.width
    let height = image.height
    guard width > 0, height > 0 else { return nil }
    let scale = min(1.0, Double(previewMaxDimension) / Double(max(width, height)))
    let targetWidth = max(1, Int((Double(width) * scale).rounded()))
    let targetHeight = max(1, Int((Double(height) * scale).rounded()))
    var bytes = [UInt8](repeating: 0, count: targetWidth * targetHeight * 4)
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
    let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
      guard let context = CGContext(
        data: buffer.baseAddress,
        width: targetWidth,
        height: targetHeight,
        bitsPerComponent: 8,
        bytesPerRow: targetWidth * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: bitmapInfo
      ) else { return false }
      context.interpolationQuality = .medium
      context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
      return true
    }
    guard drawn else { return nil }
    return [
      "width": targetWidth,
      "height": targetHeight,
      "rgba": FlutterStandardTypedData(bytes: Data(bytes)),
    ]
  }
}
