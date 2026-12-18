#include "system_key_bridge.h"

#include <flutter/standard_method_codec.h>

#include <utility>

namespace mhxy {

namespace {

SystemKeyBridge* g_bridge = nullptr;

const char* VkToKeyName(DWORD vk) {
  if (vk >= 'A' && vk <= 'Z') {
    static const char* kLetters[] = {
        "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
        "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z"};
    return kLetters[vk - 'A'];
  }
  if (vk >= '0' && vk <= '9') {
    static const char* kDigits[] = {"0", "1", "2", "3", "4",
                                    "5", "6", "7", "8", "9"};
    return kDigits[vk - '0'];
  }
  switch (vk) {
    case VK_TAB:
      return "Tab";
    case VK_SPACE:
      return "Space";
    case VK_RETURN:
      return "Enter";
    case VK_BACK:
      return "Backspace";
    case VK_DELETE:
      return "Delete";
    case VK_LEFT:
      return "ArrowLeft";
    case VK_RIGHT:
      return "ArrowRight";
    case VK_UP:
      return "ArrowUp";
    case VK_DOWN:
      return "ArrowDown";
    case VK_HOME:
      return "Home";
    case VK_END:
      return "End";
    case VK_PRIOR:
      return "PageUp";
    case VK_NEXT:
      return "PageDown";
    case VK_INSERT:
      return "Insert";
    case VK_OEM_COMMA:
      return "Comma";
    case VK_OEM_PERIOD:
      return "Period";
    case VK_OEM_2:
      return "Slash";
    case VK_OEM_1:
      return "Semicolon";
    case VK_OEM_7:
      return "Quote";
    case VK_OEM_4:
      return "BracketLeft";
    case VK_OEM_6:
      return "BracketRight";
    case VK_OEM_5:
      return "Backslash";
    case VK_OEM_MINUS:
      return "Minus";
    case VK_OEM_PLUS:
      return "Equal";
    case VK_OEM_3:
      return "Backquote";
    default:
      break;
  }
  if (vk >= VK_F1 && vk <= VK_F12) {
    static const char* kFunctionKeys[] = {"F1",  "F2",  "F3",  "F4",
                                          "F5",  "F6",  "F7",  "F8",
                                          "F9",  "F10", "F11", "F12"};
    return kFunctionKeys[vk - VK_F1];
  }
  return nullptr;
}

bool IsModifierVk(DWORD vk) {
  switch (vk) {
    case VK_SHIFT:
    case VK_LSHIFT:
    case VK_RSHIFT:
    case VK_CONTROL:
    case VK_LCONTROL:
    case VK_RCONTROL:
    case VK_MENU:
    case VK_LMENU:
    case VK_RMENU:
    case VK_LWIN:
    case VK_RWIN:
      return true;
    default:
      return false;
  }
}

bool KeyDown(DWORD vk) {
  return (::GetAsyncKeyState(static_cast<int>(vk)) & 0x8000) != 0;
}

}  // namespace

SystemKeyBridge::SystemKeyBridge(flutter::BinaryMessenger* messenger)
    : channel_(messenger,
               "mhxyhelper/system_keys",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleCall(call, std::move(result));
      });
}

SystemKeyBridge::~SystemKeyBridge() {
  channel_.SetMethodCallHandler(
      flutter::MethodCallHandler<flutter::EncodableValue>());
  SetActive(false);
}

void SystemKeyBridge::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "setActive") {
    bool active = false;
    const auto* arguments = call.arguments();
    if (arguments != nullptr) {
      if (const auto* value = std::get_if<bool>(arguments)) active = *value;
    }
    result->Success(flutter::EncodableValue(SetActive(active)));
  } else {
    result->NotImplemented();
  }
}

bool SystemKeyBridge::SetActive(bool active) {
  if (!active) {
    active_ = false;
    pressed_keys_.clear();
    if (hook_ != nullptr) {
      ::UnhookWindowsHookEx(hook_);
      hook_ = nullptr;
    }
    if (g_bridge == this) g_bridge = nullptr;
    return false;
  }

  if (hook_ == nullptr) {
    g_bridge = this;
    hook_ = ::SetWindowsHookExW(WH_KEYBOARD_LL, LowLevelKeyboardProc,
                                ::GetModuleHandleW(nullptr), 0);
    if (hook_ == nullptr) {
      g_bridge = nullptr;
      active_ = false;
      return false;
    }
  }
  active_ = true;
  pressed_keys_.clear();
  return true;
}

LRESULT CALLBACK SystemKeyBridge::LowLevelKeyboardProc(int n_code,
                                                       WPARAM wparam,
                                                       LPARAM lparam) {
  if (n_code == HC_ACTION && g_bridge != nullptr) {
    const auto* info = reinterpret_cast<const KBDLLHOOKSTRUCT*>(lparam);
    if (info != nullptr) g_bridge->HandleKeyEvent(wparam, *info);
  }
  return ::CallNextHookEx(nullptr, n_code, wparam, lparam);
}

void SystemKeyBridge::HandleKeyEvent(WPARAM wparam,
                                     const KBDLLHOOKSTRUCT& info) {
  if (!active_) return;
  if ((info.flags & LLKHF_INJECTED) != 0) return;
  const DWORD vk = info.vkCode;

  if (wparam == WM_KEYUP || wparam == WM_SYSKEYUP) {
    pressed_keys_.erase(vk);
    return;
  }
  if (wparam != WM_KEYDOWN && wparam != WM_SYSKEYDOWN) return;
  if (IsModifierVk(vk)) return;
  // 长按产生的重复 keydown 不重复记录。
  if (!pressed_keys_.insert(vk).second) return;

  const char* key_name = VkToKeyName(vk);
  if (key_name == nullptr) return;

  const bool ctrl = KeyDown(VK_CONTROL);
  const bool alt = KeyDown(VK_MENU);
  const bool shift = KeyDown(VK_SHIFT);
  const bool win = KeyDown(VK_LWIN) || KeyDown(VK_RWIN);

  std::string combo;
  if (win && !ctrl && !alt) {
    if (shift) combo += "Shift+";
    combo += "Meta+";
    combo += key_name;
  } else if (alt && !win && !ctrl && vk == VK_TAB) {
    if (shift) combo += "Shift+";
    combo += "Alt+Tab";
  } else {
    return;
  }
  EmitCombo(combo);
}

void SystemKeyBridge::EmitCombo(const std::string& combo) {
  channel_.InvokeMethod("combo",
                        std::make_unique<flutter::EncodableValue>(combo));
}

}  // namespace mhxy
