#ifndef RUNNER_SYSTEM_KEY_BRIDGE_H_
#define RUNNER_SYSTEM_KEY_BRIDGE_H_

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>

#include <memory>
#include <set>
#include <string>

namespace mhxy {

// 通道 `mhxyhelper/system_keys` 的 Windows 实现：录制期间安装 WH_KEYBOARD_LL
// 低级键盘钩子，只读观察被系统外壳消费的 Win 组合键与 Alt + Tab。
class SystemKeyBridge {
 public:
  explicit SystemKeyBridge(flutter::BinaryMessenger* messenger);
  ~SystemKeyBridge();

  SystemKeyBridge(const SystemKeyBridge&) = delete;
  SystemKeyBridge& operator=(const SystemKeyBridge&) = delete;

 private:
  void HandleCall(const flutter::MethodCall<flutter::EncodableValue>& call,
                  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  bool SetActive(bool active);
  void HandleKeyEvent(WPARAM wparam, const KBDLLHOOKSTRUCT& info);
  void EmitCombo(const std::string& combo);

  static LRESULT CALLBACK LowLevelKeyboardProc(int n_code,
                                               WPARAM wparam,
                                               LPARAM lparam);

  flutter::MethodChannel<flutter::EncodableValue> channel_;
  HHOOK hook_ = nullptr;
  bool active_ = false;
  std::set<DWORD> pressed_keys_;
};

}  // namespace mhxy

#endif  // RUNNER_SYSTEM_KEY_BRIDGE_H_
