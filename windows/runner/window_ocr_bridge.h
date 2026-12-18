#ifndef RUNNER_WINDOW_OCR_BRIDGE_H_
#define RUNNER_WINDOW_OCR_BRIDGE_H_

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>

#include <condition_variable>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>

namespace mhxy {

// 通道 `mhxyhelper/autosearch` 的 Windows 实现：
// EnumWindows 枚举候选窗口，PrintWindow / BitBlt 抓取位图，
// 后台 MTA 线程用 Windows.Media.Ocr 识别文字，再回到平台线程回复 Dart。
class WindowOcrBridge {
 public:
  explicit WindowOcrBridge(flutter::BinaryMessenger* messenger);
  ~WindowOcrBridge();

  WindowOcrBridge(const WindowOcrBridge&) = delete;
  WindowOcrBridge& operator=(const WindowOcrBridge&) = delete;

 private:
  struct OcrRequest {
    HWND hwnd = nullptr;
    bool need_image = false;
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
  };

  void HandleCall(const flutter::MethodCall<flutter::EncodableValue>& call,
                  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  static flutter::EncodableList ListWindows();
  void EnqueueOcr(const flutter::EncodableValue* arguments,
                  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void WorkerLoop();
  void PostToPlatformThread(std::function<void()> callback);

  static LRESULT CALLBACK DispatcherProc(HWND hwnd,
                                         UINT message,
                                         WPARAM wparam,
                                         LPARAM lparam);

  flutter::MethodChannel<flutter::EncodableValue> channel_;
  HWND dispatcher_window_ = nullptr;

  std::mutex queue_mutex_;
  std::condition_variable queue_cv_;
  std::deque<OcrRequest> queue_;
  bool shutting_down_ = false;
  std::thread worker_;
};

}  // namespace mhxy

#endif  // RUNNER_WINDOW_OCR_BRIDGE_H_
