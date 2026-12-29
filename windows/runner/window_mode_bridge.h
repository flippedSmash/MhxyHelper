#ifndef RUNNER_WINDOW_MODE_BRIDGE_H_
#define RUNNER_WINDOW_MODE_BRIDGE_H_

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
#include <optional>

namespace mhxy {

// 通道 `mhxyhelper/window` 的 Windows 实现：小窗模式（独立紧凑窗口）以及最小化 / 最大化 / 关闭。
class WindowModeBridge {
 public:
  WindowModeBridge(flutter::BinaryMessenger* messenger, HWND window);
  ~WindowModeBridge();

  WindowModeBridge(const WindowModeBridge&) = delete;
  WindowModeBridge& operator=(const WindowModeBridge&) = delete;

 private:
  struct SavedState {
    RECT rect{};
    bool maximized = false;
  };

  void HandleCall(const flutter::MethodCall<flutter::EncodableValue>& call,
                  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  bool IsUsableWindow() const;
  bool EnterMini(double width, double height);
  bool ExitMini();
  bool Minimize();
  bool ToggleMaximize();
  bool Close();

  HWND window_;
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  std::optional<SavedState> saved_;
};

}  // namespace mhxy

#endif  // RUNNER_WINDOW_MODE_BRIDGE_H_
