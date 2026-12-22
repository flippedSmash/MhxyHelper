#ifndef RUNNER_EXTERNAL_LINK_BRIDGE_H_
#define RUNNER_EXTERNAL_LINK_BRIDGE_H_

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
#include <string>

namespace mhxy {

// 通道 `mhxyhelper/url` 的 Windows 实现：仅允许 http/https 链接，交给系统默认浏览器打开。
class ExternalLinkBridge {
 public:
  explicit ExternalLinkBridge(flutter::BinaryMessenger* messenger);
  ~ExternalLinkBridge();

  ExternalLinkBridge(const ExternalLinkBridge&) = delete;
  ExternalLinkBridge& operator=(const ExternalLinkBridge&) = delete;

 private:
  void HandleCall(const flutter::MethodCall<flutter::EncodableValue>& call,
                  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::MethodChannel<flutter::EncodableValue> channel_;
};

}  // namespace mhxy

#endif  // RUNNER_EXTERNAL_LINK_BRIDGE_H_
