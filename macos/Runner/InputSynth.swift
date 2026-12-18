import ApplicationServices
import CoreGraphics
import FlutterMacOS
import Foundation

/// Replays recorded scripts against the real system: key combinations (including
/// system shortcuts such as ⌘ + Tab), typed text, clicks and scrolls are posted
/// with CGEvent. Posting events requires Accessibility trust for this app.
final class InputSynth {
  private static let channelName = "mhxyhelper/playback"

  private var channel: FlutterMethodChannel?
  private let queue = DispatchQueue(label: "com.mhxyhelper.input.playback")
  private var workItems: [DispatchWorkItem] = []
  private var activity: NSObjectProtocol?

  private static let keyCodes: [String: CGKeyCode] = [
    "A": 0x00, "S": 0x01, "D": 0x02, "F": 0x03, "H": 0x04, "G": 0x05, "Z": 0x06, "X": 0x07,
    "C": 0x08, "V": 0x09, "B": 0x0B, "Q": 0x0C, "W": 0x0D, "E": 0x0E, "R": 0x0F, "Y": 0x10,
    "T": 0x11, "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "6": 0x16, "5": 0x17, "Equal": 0x18,
    "9": 0x19, "7": 0x1A, "Minus": 0x1B, "8": 0x1C, "0": 0x1D, "BracketRight": 0x1E, "O": 0x1F,
    "U": 0x20, "BracketLeft": 0x21, "I": 0x22, "P": 0x23, "Enter": 0x24, "L": 0x25, "J": 0x26,
    "Quote": 0x27, "K": 0x28, "Semicolon": 0x29, "Backslash": 0x2A, "Comma": 0x2B, "Slash": 0x2C,
    "N": 0x2D, "M": 0x2E, "Period": 0x2F, "Tab": 0x30, "Space": 0x31, "Backquote": 0x32,
    "Backspace": 0x33, "Escape": 0x35,
    "F1": 0x7A, "F2": 0x78, "F3": 0x63, "F4": 0x76, "F5": 0x60, "F6": 0x61, "F7": 0x62,
    "F8": 0x64, "F9": 0x65, "F10": 0x6D, "F11": 0x67, "F12": 0x6F,
    "Home": 0x73, "PageUp": 0x74, "Delete": 0x75, "End": 0x77, "PageDown": 0x79,
    "ArrowLeft": 0x7B, "ArrowRight": 0x7C, "ArrowDown": 0x7D, "ArrowUp": 0x7E, "Insert": 0x72,
  ]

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
      case "play":
        self.play(call.arguments as? [String: Any] ?? [:], result: result)
      case "stop":
        self.stop()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  private func requestAccess() -> Bool {
    if AXIsProcessTrusted() { return true }
    let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    let options = [key: true] as CFDictionary
    return AXIsProcessTrustedWithOptions(options)
  }

  private func play(_ args: [String: Any], result: FlutterResult) {
    guard AXIsProcessTrusted() else {
      result(false)
      return
    }
    guard let steps = args["steps"] as? [[String: Any]],
          let offsets = args["offsets"] as? [NSNumber],
          offsets.count == steps.count else {
      result(false)
      return
    }
    stop()
    let totalMs = (args["totalMs"] as? NSNumber)?.intValue ?? 0
    activity = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiated, .idleSystemSleepDisabled],
      reason: "Executing MhxyHelper script"
    )
    let start = DispatchTime.now()
    var items: [DispatchWorkItem] = []
    for (index, step) in steps.enumerated() {
      let delay = Double(offsets[index].intValue) / 1000.0
      let item = DispatchWorkItem { [weak self] in self?.dispatch(step) }
      items.append(item)
      queue.asyncAfter(deadline: start + delay, execute: item)
    }
    let finish = DispatchWorkItem { [weak self] in
      DispatchQueue.main.async {
        self?.workItems.removeAll()
        self?.endActivity()
      }
    }
    items.append(finish)
    queue.asyncAfter(deadline: start + .milliseconds(max(0, totalMs)), execute: finish)
    workItems = items
    result(true)
  }

  private func stop() {
    for item in workItems { item.cancel() }
    workItems.removeAll()
    endActivity()
  }

  private func endActivity() {
    if let activity {
      ProcessInfo.processInfo.endActivity(activity)
      self.activity = nil
    }
  }

  private func dispatch(_ step: [String: Any]) {
    guard let type = step["type"] as? String else { return }
    let source = CGEventSource(stateID: .hidSystemState)
    switch type {
    case "key":
      if let combo = step["key"] as? String { postCombo(combo, source: source) }
    case "text":
      if let text = step["text"] as? String { postText(text, source: source) }
    case "click":
      let x = (step["x"] as? NSNumber)?.doubleValue ?? 0
      let y = (step["y"] as? NSNumber)?.doubleValue ?? 0
      let button = (step["button"] as? String) ?? "left"
      postClick(virtualX: x, virtualY: y, button: button, source: source)
    case "scroll":
      let amount = (step["amount"] as? NSNumber)?.intValue ?? 1
      let direction = (step["direction"] as? String) ?? "down"
      postScroll(direction: direction, amount: amount, source: source)
    default:
      break
    }
  }

  private func postCombo(_ combo: String, source: CGEventSource?) {
    var flags: CGEventFlags = []
    var primary = ""
    for part in combo.split(separator: "+") {
      let token = part.trimmingCharacters(in: .whitespaces)
      switch token {
      case "Ctrl": flags.insert(.maskControl)
      case "Alt": flags.insert(.maskAlternate)
      case "Shift": flags.insert(.maskShift)
      case "Meta": flags.insert(.maskCommand)
      default: primary = token
      }
    }
    guard let code = Self.keyCodes[primary],
          let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
          let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) else { return }
    down.flags = flags
    up.flags = flags
    down.post(tap: .cghidEventTap)
    usleep(35_000)
    up.post(tap: .cghidEventTap)
  }

  private func postText(_ text: String, source: CGEventSource?) {
    for character in text {
      let units = Array(String(character).utf16)
      guard !units.isEmpty,
            let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else { continue }
      down.flags = []
      up.flags = []
      units.withUnsafeBufferPointer { buffer in
        down.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
        up.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
      }
      down.post(tap: .cghidEventTap)
      usleep(12_000)
      up.post(tap: .cghidEventTap)
      usleep(8_000)
    }
  }

  private func postClick(virtualX: Double, virtualY: Double, button: String, source: CGEventSource?) {
    let bounds = CGDisplayBounds(CGMainDisplayID())
    let fx = min(max(virtualX, 0) / 1920.0, 1)
    let fy = min(max(virtualY, 0) / 1080.0, 1)
    let point = CGPoint(
      x: bounds.origin.x + fx * bounds.width,
      y: bounds.origin.y + fy * bounds.height
    )
    if let move = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left) {
      move.post(tap: .cghidEventTap)
      usleep(15_000)
    }
    switch button {
    case "right":
      CGEvent(mouseEventSource: source, mouseType: .rightMouseDown, mouseCursorPosition: point, mouseButton: .right)?.post(tap: .cghidEventTap)
      usleep(30_000)
      CGEvent(mouseEventSource: source, mouseType: .rightMouseUp, mouseCursorPosition: point, mouseButton: .right)?.post(tap: .cghidEventTap)
    case "double":
      for clickState in 1...2 {
        let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)
        down?.setIntegerValueField(.mouseEventClickState, value: Int64(clickState))
        down?.post(tap: .cghidEventTap)
        usleep(20_000)
        let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        up?.setIntegerValueField(.mouseEventClickState, value: Int64(clickState))
        up?.post(tap: .cghidEventTap)
        usleep(clickState == 1 ? 60_000 : 0)
      }
    default:
      CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
      usleep(30_000)
      CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    }
  }

  private func postScroll(direction: String, amount: Int, source: CGEventSource?) {
    let lines = Int32(max(1, min(amount, 10))) * (direction == "up" ? 1 : -1)
    CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
  }
}
