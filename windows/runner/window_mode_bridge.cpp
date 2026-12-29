#include "window_mode_bridge.h"

#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>

#include <algorithm>
#include <cmath>
#include <utility>

#include "native_bridge_utils.h"

namespace mhxy {

namespace {

using AdjustWindowRectExForDpiFn = BOOL(WINAPI*)(LPRECT, DWORD, BOOL, DWORD, UINT);

void AdjustFrameForDpi(RECT* rect,
                       DWORD style,
                       DWORD ex_style,
                       UINT dpi) {
  static AdjustWindowRectExForDpiFn adjust_for_dpi = [] {
    HMODULE user32 = ::GetModuleHandleW(L"user32.dll");
    if (user32 == nullptr) return static_cast<AdjustWindowRectExForDpiFn>(nullptr);
    return reinterpret_cast<AdjustWindowRectExForDpiFn>(
        ::GetProcAddress(user32, "AdjustWindowRectExForDpi"));
  }();
  if (adjust_for_dpi != nullptr) {
    adjust_for_dpi(rect, style, FALSE, ex_style, dpi);
    return;
  }
  ::AdjustWindowRectEx(rect, style, FALSE, ex_style);
}

}  // namespace

WindowModeBridge::WindowModeBridge(flutter::BinaryMessenger* messenger,
                                   HWND window)
    : window_(window),
      channel_(messenger,
               "mhxyhelper/window",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleCall(call, std::move(result));
      });
}

WindowModeBridge::~WindowModeBridge() {
  channel_.SetMethodCallHandler(
      flutter::MethodCallHandler<flutter::EncodableValue>());
}

bool WindowModeBridge::IsUsableWindow() const {
  return window_ != nullptr && ::IsWindow(window_) != FALSE;
}

void WindowModeBridge::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "enterMini") {
    const auto* arguments = call.arguments();
    const auto* map = arguments == nullptr ? nullptr : ValueAsMap(*arguments);
    if (map == nullptr) {
      result->Error("invalid_size", "Mini window size is required.");
      return;
    }
    const double width = MapDouble(*map, "width", 0.0);
    const double height = MapDouble(*map, "height", 0.0);
    if (!(width > 0.0) || !(height > 0.0)) {
      result->Error("invalid_size", "Mini window size must be positive.");
      return;
    }
    result->Success(flutter::EncodableValue(EnterMini(width, height)));
    return;
  }
  if (method == "exitMini") {
    result->Success(flutter::EncodableValue(ExitMini()));
    return;
  }
  if (method == "minimize") {
    result->Success(flutter::EncodableValue(Minimize()));
    return;
  }
  if (method == "toggleMaximize") {
    result->Success(flutter::EncodableValue(ToggleMaximize()));
    return;
  }
  if (method == "close") {
    result->Success(flutter::EncodableValue(Close()));
    return;
  }
  result->NotImplemented();
}

bool WindowModeBridge::EnterMini(double width, double height) {
  if (!IsUsableWindow()) return false;
  if (saved_.has_value()) return true;

  if (::IsIconic(window_)) {
    ::ShowWindow(window_, SW_RESTORE);
  }
  const bool was_maximized = ::IsZoomed(window_) != FALSE;
  if (was_maximized) {
    ::ShowWindow(window_, SW_RESTORE);
  }

  SavedState state;
  state.maximized = was_maximized;
  ::GetWindowRect(window_, &state.rect);

  const LONG_PTR style = ::GetWindowLongPtrW(window_, GWL_STYLE);
  const LONG_PTR ex_style = ::GetWindowLongPtrW(window_, GWL_EXSTYLE);

  UINT dpi = FlutterDesktopGetDpiForHWND(window_);
  if (dpi == 0) dpi = 96;
  const double scale = static_cast<double>(dpi) / 96.0;
  const int client_width =
      std::max(1, static_cast<int>(std::lround(width * scale)));
  const int client_height =
      std::max(1, static_cast<int>(std::lround(height * scale)));

  RECT frame_rect{0, 0, client_width, client_height};
  AdjustFrameForDpi(&frame_rect,
                    static_cast<DWORD>(style),
                    static_cast<DWORD>(ex_style),
                    dpi);
  int outer_width = frame_rect.right - frame_rect.left;
  int outer_height = frame_rect.bottom - frame_rect.top;

  RECT work = state.rect;
  MONITORINFO monitor_info{};
  monitor_info.cbSize = sizeof(monitor_info);
  if (::GetMonitorInfoW(::MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST),
                        &monitor_info)) {
    work = monitor_info.rcWork;
  }
  outer_width = std::min(outer_width,
                         static_cast<int>(work.right - work.left));
  outer_height = std::min(outer_height,
                          static_cast<int>(work.bottom - work.top));

  const long current_width = state.rect.right - state.rect.left;
  long x = state.rect.left + (current_width - outer_width) / 2;
  long y = state.rect.top;
  const long max_x = std::max<long>(work.left, work.right - outer_width);
  const long max_y = std::max<long>(work.top, work.bottom - outer_height);
  x = std::min(std::max<long>(x, work.left), max_x);
  y = std::min(std::max<long>(y, work.top), max_y);

  saved_ = state;
  ::SetWindowPos(window_, nullptr, static_cast<int>(x), static_cast<int>(y),
                 outer_width, outer_height,
                 SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  return true;
}

bool WindowModeBridge::ExitMini() {
  if (!IsUsableWindow() || !saved_.has_value()) return false;
  const SavedState state = *saved_;
  saved_.reset();

  if (::IsZoomed(window_)) {
    ::ShowWindow(window_, SW_RESTORE);
  }
  const int width = state.rect.right - state.rect.left;
  const int height = state.rect.bottom - state.rect.top;
  ::SetWindowPos(window_, nullptr, state.rect.left, state.rect.top, width,
                 height,
                 SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  if (state.maximized) {
    ::ShowWindow(window_, SW_MAXIMIZE);
  }
  return true;
}

bool WindowModeBridge::Minimize() {
  if (!IsUsableWindow()) return false;
  ::ShowWindow(window_, SW_MINIMIZE);
  return true;
}

bool WindowModeBridge::ToggleMaximize() {
  if (!IsUsableWindow()) return false;
  if (::IsZoomed(window_)) {
    ::ShowWindow(window_, SW_RESTORE);
  } else {
    ::ShowWindow(window_, SW_MAXIMIZE);
  }
  return true;
}

bool WindowModeBridge::Close() {
  if (!IsUsableWindow()) return false;
  ::PostMessageW(window_, WM_CLOSE, 0, 0);
  return true;
}

}  // namespace mhxy
