#include "flutter_window.h"

#include <optional>

#include "external_link_bridge.h"
#include "flutter/generated_plugin_registrant.h"
#include "input_playback.h"
#include "system_key_bridge.h"
#include "window_mode_bridge.h"
#include "window_ocr_bridge.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  flutter::BinaryMessenger* messenger =
      flutter_controller_->engine()->messenger();
  input_playback_ = std::make_unique<mhxy::InputPlayback>(messenger);
  system_key_bridge_ = std::make_unique<mhxy::SystemKeyBridge>(messenger);
  window_ocr_bridge_ = std::make_unique<mhxy::WindowOcrBridge>(messenger);
  external_link_bridge_ = std::make_unique<mhxy::ExternalLinkBridge>(messenger);
  window_mode_bridge_ =
      std::make_unique<mhxy::WindowModeBridge>(messenger, GetHandle());

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  // Bridges hold channel handlers and worker threads bound to the engine, so
  // tear them down before releasing the controller.
  window_mode_bridge_.reset();
  external_link_bridge_.reset();
  window_ocr_bridge_.reset();
  system_key_bridge_.reset();
  input_playback_.reset();

  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
