import CoreGraphics
import FlutterMacOS

/// Observes macOS system-reserved shortcuts (⌘ + Tab / ⇧⌘ + Tab / ⌘ + Space) with a
/// listen-only session event tap. The system (Dock / Spotlight) consumes these
/// key presses before they reach Flutter's key event pipeline, so the runner
/// forwards them to Dart while recording is active.
final class SystemKeyTap {
  private static let channelName = "mhxyhelper/system_keys"

  private var channel: FlutterMethodChannel?
  private var tap: CFMachPort?
  private var runLoopSource: CFRunLoopSource?
  private var active = false
  private var prompted = false

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setActive", let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      let on = (call.arguments as? Bool) ?? false
      result(self.setActive(on))
    }
    self.channel = channel
  }

  @discardableResult
  private func setActive(_ on: Bool) -> Bool {
    active = on
    if on {
      ensureTap()
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    } else if let tap {
      CGEvent.tapEnable(tap: tap, enable: false)
    }
    return on && tap != nil
  }

  private func ensureTap() {
    if tap != nil { return }
    if !CGPreflightListenEventAccess() {
      if !prompted {
        prompted = true
        _ = CGRequestListenEventAccess()
      }
      if !CGPreflightListenEventAccess() { return }
    }
    let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
      | CGEventMask(1 << CGEventType.tapDisabledByTimeout.rawValue)
      | CGEventMask(1 << CGEventType.tapDisabledByUserInput.rawValue)
    let userInfo = Unmanaged.passUnretained(self).toOpaque()
    guard let created = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .listenOnly,
      eventsOfInterest: mask,
      callback: { _, type, event, refcon in
        if let refcon {
          let observer = Unmanaged<SystemKeyTap>.fromOpaque(refcon).takeUnretainedValue()
          observer.handle(type: type, event: event)
        }
        return Unmanaged.passUnretained(event)
      },
      userInfo: userInfo
    ) else { return }
    tap = created
    runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0)
    if let runLoopSource {
      CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
    }
    CGEvent.tapEnable(tap: created, enable: active)
  }

  private func handle(type: CGEventType, event: CGEvent) {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      if active, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
      return
    }
    guard active, type == .keyDown else { return }
    if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return }
    let flags = event.flags
    guard flags.contains(.maskCommand),
          !flags.contains(.maskControl),
          !flags.contains(.maskAlternate) else { return }
    let key: String
    switch Int(event.getIntegerValueField(.keyboardEventKeycode)) {
    case 48: key = "Tab"
    case 49: key = "Space"
    default: return
    }
    var parts: [String] = []
    if flags.contains(.maskShift) { parts.append("Shift") }
    parts.append("Meta")
    parts.append(key)
    channel?.invokeMethod("combo", arguments: parts.joined(separator: "+"))
  }
}
