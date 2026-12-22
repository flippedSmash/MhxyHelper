#include "external_link_bridge.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <utility>

namespace mhxy {

namespace {

std::wstring Utf8ToWide(const std::string& input) {
  if (input.empty()) return std::wstring();
  const int length = ::MultiByteToWideChar(CP_UTF8, 0, input.data(),
                                           static_cast<int>(input.size()),
                                           nullptr, 0);
  if (length <= 0) return std::wstring();
  std::wstring output(static_cast<size_t>(length), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, input.data(),
                        static_cast<int>(input.size()), output.data(), length);
  return output;
}

bool StartsWithIgnoreCase(const std::wstring& value, const wchar_t* prefix) {
  size_t index = 0;
  for (; prefix[index] != L'\0'; ++index) {
    if (index >= value.size()) return false;
    wchar_t ch = value[index];
    if (ch >= L'A' && ch <= L'Z') ch = static_cast<wchar_t>(ch + (L'a' - L'A'));
    if (ch != prefix[index]) return false;
  }
  return true;
}

bool IsWebUrl(const std::wstring& url) {
  return StartsWithIgnoreCase(url, L"http://") ||
         StartsWithIgnoreCase(url, L"https://");
}

}  // namespace

ExternalLinkBridge::ExternalLinkBridge(flutter::BinaryMessenger* messenger)
    : channel_(messenger,
               "mhxyhelper/url",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleCall(call, std::move(result));
      });
}

ExternalLinkBridge::~ExternalLinkBridge() {
  channel_.SetMethodCallHandler(
      flutter::MethodCallHandler<flutter::EncodableValue>());
}

void ExternalLinkBridge::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() != "open") {
    result->NotImplemented();
    return;
  }
  const auto* arguments = call.arguments();
  const std::string* raw_url = nullptr;
  if (arguments != nullptr) {
    raw_url = std::get_if<std::string>(arguments);
  }
  if (raw_url == nullptr) {
    result->Error("invalid_url", "URL must be a string.");
    return;
  }
  const std::wstring url = Utf8ToWide(*raw_url);
  if (!IsWebUrl(url)) {
    result->Error("invalid_url", "Only http and https URLs are supported.");
    return;
  }
  const HINSTANCE instance = ::ShellExecuteW(
      nullptr, L"open", url.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
  const bool opened = reinterpret_cast<INT_PTR>(instance) > 32;
  result->Success(flutter::EncodableValue(opened));
}

}  // namespace mhxy
