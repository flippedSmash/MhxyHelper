#include "window_ocr_bridge.h"

#include <dwmapi.h>

#ifdef GetCurrentTime
#undef GetCurrentTime
#endif

#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Globalization.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Security.Cryptography.h>
#include <winrt/Windows.Storage.Streams.h>

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cmath>
#include <string>
#include <utility>
#include <vector>

#include "native_bridge_utils.h"

namespace mhxy {

namespace {

constexpr UINT kDispatchMessage = WM_APP + 1;
constexpr wchar_t kDispatchWindowClass[] = L"MhxyHelperNativeDispatcher";

struct WindowEnumContext {
  DWORD own_pid = 0;
  flutter::EncodableList windows;
};

bool IsCloaked(HWND hwnd) {
  DWORD cloaked = 0;
  if (SUCCEEDED(::DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, &cloaked,
                                        sizeof(cloaked)))) {
    return cloaked != 0;
  }
  return false;
}

std::wstring ProcessOwnerName(DWORD pid) {
  std::wstring owner;
  HANDLE process = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (process == nullptr) return owner;
  wchar_t path[MAX_PATH] = {};
  DWORD length = MAX_PATH;
  if (::QueryFullProcessImageNameW(process, 0, path, &length) != FALSE &&
      length > 0) {
    std::wstring full(path, length);
    const size_t slash = full.find_last_of(L"\\/");
    owner = slash == std::wstring::npos ? full : full.substr(slash + 1);
    if (owner.size() > 4) {
      std::wstring suffix = owner.substr(owner.size() - 4);
      for (wchar_t& ch : suffix) {
        if (ch >= L'A' && ch <= L'Z') ch = static_cast<wchar_t>(ch - L'A' + L'a');
      }
      if (suffix == L".exe") owner.resize(owner.size() - 4);
    }
  }
  ::CloseHandle(process);
  return owner;
}

BOOL CALLBACK EnumWindowsCallback(HWND hwnd, LPARAM lparam) {
  auto* context = reinterpret_cast<WindowEnumContext*>(lparam);
  if (context == nullptr) return TRUE;
  if (::IsWindowVisible(hwnd) == FALSE || ::IsIconic(hwnd) != FALSE) return TRUE;

  DWORD pid = 0;
  ::GetWindowThreadProcessId(hwnd, &pid);
  if (pid == context->own_pid) return TRUE;

  const LONG_PTR ex_style = ::GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  if ((ex_style & WS_EX_TOOLWINDOW) != 0) return TRUE;
  if (IsCloaked(hwnd)) return TRUE;

  wchar_t class_buffer[256] = {};
  const int class_length = ::GetClassNameW(hwnd, class_buffer, 256);
  const std::wstring class_name(class_buffer,
                                class_length > 0 ? static_cast<size_t>(class_length) : 0);
  if (class_name == L"Progman" || class_name == L"WorkerW" ||
      class_name == L"Shell_TrayWnd" || class_name == L"Shell_SecondaryTrayWnd" ||
      class_name == L"Windows.UI.Core.CoreWindow") {
    return TRUE;
  }

  RECT rect{};
  if (::GetWindowRect(hwnd, &rect) == FALSE) return TRUE;
  const int width = static_cast<int>(rect.right - rect.left);
  const int height = static_cast<int>(rect.bottom - rect.top);
  if (width < 160 || height < 120) return TRUE;

  wchar_t title_buffer[512] = {};
  const int title_length = ::GetWindowTextW(hwnd, title_buffer, 512);
  const std::wstring title(title_buffer,
                           title_length > 0 ? static_cast<size_t>(title_length) : 0);
  const std::wstring owner = ProcessOwnerName(pid);

  flutter::EncodableMap item;
  item[flutter::EncodableValue("id")] = flutter::EncodableValue(
      static_cast<int64_t>(reinterpret_cast<intptr_t>(hwnd)));
  item[flutter::EncodableValue("owner")] = flutter::EncodableValue(WideToUtf8(owner));
  item[flutter::EncodableValue("title")] = flutter::EncodableValue(WideToUtf8(title));
  item[flutter::EncodableValue("width")] = flutter::EncodableValue(width);
  item[flutter::EncodableValue("height")] = flutter::EncodableValue(height);
  context->windows.push_back(flutter::EncodableValue(std::move(item)));
  return TRUE;
}

bool HasVisibleContent(const uint8_t* pixels, int width, int height) {
  if (pixels == nullptr || width <= 0 || height <= 0) return false;
  const int step_x = std::max(1, width / 24);
  const int step_y = std::max(1, height / 24);
  int lit = 0;
  int samples = 0;
  for (int y = 0; y < height; y += step_y) {
    for (int x = 0; x < width; x += step_x) {
      const size_t offset =
          (static_cast<size_t>(y) * static_cast<size_t>(width) + static_cast<size_t>(x)) * 4;
      const uint8_t blue = pixels[offset];
      const uint8_t green = pixels[offset + 1];
      const uint8_t red = pixels[offset + 2];
      if (red > 10 || green > 10 || blue > 10) ++lit;
      ++samples;
    }
  }
  return samples > 0 && lit > 0;
}

bool CaptureWindow(HWND hwnd,
                   int* out_width,
                   int* out_height,
                   std::vector<uint8_t>* out_pixels) {
  if (::IsWindow(hwnd) == FALSE || ::IsIconic(hwnd) != FALSE) return false;

  RECT rect{};
  if (::GetWindowRect(hwnd, &rect) == FALSE) return false;
  const int width = static_cast<int>(rect.right - rect.left);
  const int height = static_cast<int>(rect.bottom - rect.top);
  if (width < 16 || height < 16 || width > 8192 || height > 8192) return false;

  HDC screen_dc = ::GetDC(nullptr);
  if (screen_dc == nullptr) return false;
  HDC memory_dc = ::CreateCompatibleDC(screen_dc);
  if (memory_dc == nullptr) {
    ::ReleaseDC(nullptr, screen_dc);
    return false;
  }

  BITMAPINFO bitmap_info{};
  bitmap_info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bitmap_info.bmiHeader.biWidth = static_cast<LONG>(width);
  bitmap_info.bmiHeader.biHeight = static_cast<LONG>(-height);
  bitmap_info.bmiHeader.biPlanes = 1;
  bitmap_info.bmiHeader.biBitCount = 32;
  bitmap_info.bmiHeader.biCompression = BI_RGB;

  void* bits = nullptr;
  HBITMAP bitmap = ::CreateDIBSection(screen_dc, &bitmap_info, DIB_RGB_COLORS,
                                      &bits, nullptr, 0);
  if (bitmap == nullptr || bits == nullptr) {
    if (bitmap != nullptr) ::DeleteObject(bitmap);
    ::DeleteDC(memory_dc);
    ::ReleaseDC(nullptr, screen_dc);
    return false;
  }
  HGDIOBJ old_object = ::SelectObject(memory_dc, bitmap);

  // PW_RENDERFULLCONTENT 能抓到 DWM / 硬件加速窗口的内容；失败则退回屏幕 BitBlt。
  constexpr UINT kPrintWindowRenderFullContent = 0x00000002;
  BOOL printed = ::PrintWindow(hwnd, memory_dc, kPrintWindowRenderFullContent);
  ::GdiFlush();
  auto* pixel_bytes = static_cast<const uint8_t*>(bits);
  const size_t byte_count =
      static_cast<size_t>(width) * static_cast<size_t>(height) * 4;
  bool usable = printed != FALSE && HasVisibleContent(pixel_bytes, width, height);

  if (!usable) {
    ::BitBlt(memory_dc, 0, 0, width, height, screen_dc, rect.left, rect.top,
             SRCCOPY | CAPTUREBLT);
    ::GdiFlush();
    usable = HasVisibleContent(pixel_bytes, width, height);
  }

  if (usable) {
    out_pixels->assign(pixel_bytes, pixel_bytes + byte_count);
    // GDI 位图的 alpha 字节通常是 0，统一改为不透明，避免 OCR 把整图当作透明。
    for (size_t i = 3; i < out_pixels->size(); i += 4) {
      (*out_pixels)[i] = 0xFF;
    }
    *out_width = width;
    *out_height = height;
  }

  ::SelectObject(memory_dc, old_object);
  ::DeleteObject(bitmap);
  ::DeleteDC(memory_dc);
  ::ReleaseDC(nullptr, screen_dc);
  return usable;
}

struct PreviewImage {
  int width = 0;
  int height = 0;
  std::vector<uint8_t> rgba;
};

PreviewImage DownscaleToRgba(const std::vector<uint8_t>& pixels,
                             int width,
                             int height,
                             int max_dimension = 640) {
  PreviewImage out;
  if (width <= 0 || height <= 0 ||
      pixels.size() < static_cast<size_t>(width) * static_cast<size_t>(height) * 4) {
    return out;
  }
  const double scale = std::min(
      1.0, static_cast<double>(max_dimension) /
               static_cast<double>(std::max(width, height)));
  out.width = std::max(1, static_cast<int>(std::lround(width * scale)));
  out.height = std::max(1, static_cast<int>(std::lround(height * scale)));
  out.rgba.resize(static_cast<size_t>(out.width) * static_cast<size_t>(out.height) * 4);
  for (int y = 0; y < out.height; ++y) {
    const int sy = std::min(
        height - 1,
        static_cast<int>((static_cast<double>(y) + 0.5) * height / out.height));
    for (int x = 0; x < out.width; ++x) {
      const int sx = std::min(
          width - 1,
          static_cast<int>((static_cast<double>(x) + 0.5) * width / out.width));
      const size_t src = (static_cast<size_t>(sy) * width + sx) * 4;
      const size_t dst = (static_cast<size_t>(y) * out.width + x) * 4;
      out.rgba[dst] = pixels[src + 2];
      out.rgba[dst + 1] = pixels[src + 1];
      out.rgba[dst + 2] = pixels[src];
      out.rgba[dst + 3] = 0xFF;
    }
  }
  return out;
}

winrt::Windows::Media::Ocr::OcrEngine CreateOcrEngine() {
  using winrt::Windows::Globalization::Language;
  using winrt::Windows::Media::Ocr::OcrEngine;

  const wchar_t* preferred_tags[] = {L"zh-Hans-CN", L"zh-CN", L"zh-Hans"};
  for (const wchar_t* tag : preferred_tags) {
    try {
      Language language{winrt::hstring{tag}};
      if (OcrEngine::IsLanguageSupported(language)) {
        auto engine = OcrEngine::TryCreateFromLanguage(language);
        if (engine) return engine;
      }
    } catch (...) {
      // 某些精简系统上构造 Language 可能抛异常，继续尝试其他语言。
    }
  }
  for (const auto& language : OcrEngine::AvailableRecognizerLanguages()) {
    const std::wstring tag(language.LanguageTag().c_str());
    if (tag.rfind(L"zh", 0) == 0) {
      auto engine = OcrEngine::TryCreateFromLanguage(language);
      if (engine) return engine;
    }
  }
  return OcrEngine::TryCreateFromUserProfileLanguages();
}

bool RecognizePixels(const std::vector<uint8_t>& pixels,
                     int width,
                     int height,
                     flutter::EncodableList* out_lines) {
  using winrt::Windows::Graphics::Imaging::BitmapPixelFormat;
  using winrt::Windows::Graphics::Imaging::SoftwareBitmap;
  using winrt::Windows::Media::Ocr::OcrEngine;
  using winrt::Windows::Security::Cryptography::CryptographicBuffer;

  if (pixels.empty() || width <= 0 || height <= 0) return false;

  try {
    const auto max_dimension = OcrEngine::MaxImageDimension();
    if (static_cast<uint32_t>(width) > max_dimension ||
        static_cast<uint32_t>(height) > max_dimension) {
      return false;
    }

    auto buffer = CryptographicBuffer::CreateFromByteArray(
        winrt::array_view<const uint8_t>(pixels.data(),
                                         pixels.data() + pixels.size()));
    SoftwareBitmap bitmap = SoftwareBitmap::CreateCopyFromBuffer(
        buffer, BitmapPixelFormat::Bgra8, width, height);
    OcrEngine engine = CreateOcrEngine();
    if (!engine) return false;

    const auto result = engine.RecognizeAsync(bitmap).get();

    struct LineBox {
      std::wstring text;
      double x = 0.0;
      double y = 0.0;
      double width = 0.0;
      double height = 0.0;
    };
    std::vector<LineBox> lines;
    const double image_width = static_cast<double>(width);
    const double image_height = static_cast<double>(height);

    for (const auto& line : result.Lines()) {
      const std::wstring full_text(line.Text().c_str());
      size_t begin = 0;
      while (begin < full_text.size() &&
             (full_text[begin] == L' ' || full_text[begin] == L'\t' ||
              full_text[begin] == L'\r' || full_text[begin] == L'\n')) {
        ++begin;
      }
      size_t end = full_text.size();
      while (end > begin &&
             (full_text[end - 1] == L' ' || full_text[end - 1] == L'\t' ||
              full_text[end - 1] == L'\r' || full_text[end - 1] == L'\n')) {
        --end;
      }
      const std::wstring text = full_text.substr(begin, end - begin);
      if (text.empty()) continue;

      double min_x = 0.0;
      double min_y = 0.0;
      double max_x = 0.0;
      double max_y = 0.0;
      bool has_box = false;
      for (const auto& word : line.Words()) {
        const auto rect = word.BoundingRect();
        const double left = static_cast<double>(rect.X);
        const double top = static_cast<double>(rect.Y);
        const double right = left + static_cast<double>(rect.Width);
        const double bottom = top + static_cast<double>(rect.Height);
        if (!has_box) {
          min_x = left;
          min_y = top;
          max_x = right;
          max_y = bottom;
          has_box = true;
        } else {
          min_x = std::min(min_x, left);
          min_y = std::min(min_y, top);
          max_x = std::max(max_x, right);
          max_y = std::max(max_y, bottom);
        }
      }
      if (!has_box) continue;

      LineBox box;
      box.text = text;
      box.x = std::clamp(min_x / image_width, 0.0, 1.0);
      box.y = std::clamp(min_y / image_height, 0.0, 1.0);
      box.width = std::clamp((max_x - min_x) / image_width, 0.0, 1.0);
      box.height = std::clamp((max_y - min_y) / image_height, 0.0, 1.0);
      lines.push_back(std::move(box));
    }

    std::sort(lines.begin(), lines.end(),
              [](const LineBox& a, const LineBox& b) {
                const int row_a = static_cast<int>(std::floor(a.y / 0.01));
                const int row_b = static_cast<int>(std::floor(b.y / 0.01));
                if (row_a != row_b) return row_a < row_b;
                return a.x < b.x;
              });

    for (const auto& line : lines) {
      flutter::EncodableMap item;
      item[flutter::EncodableValue("text")] = flutter::EncodableValue(WideToUtf8(line.text));
      item[flutter::EncodableValue("x")] = flutter::EncodableValue(line.x);
      item[flutter::EncodableValue("y")] = flutter::EncodableValue(line.y);
      item[flutter::EncodableValue("w")] = flutter::EncodableValue(line.width);
      item[flutter::EncodableValue("h")] = flutter::EncodableValue(line.height);
      out_lines->push_back(flutter::EncodableValue(std::move(item)));
    }
    return true;
  } catch (const winrt::hresult_error&) {
    return false;
  } catch (...) {
    return false;
  }
}

}  // namespace

WindowOcrBridge::WindowOcrBridge(flutter::BinaryMessenger* messenger)
    : channel_(messenger,
               "mhxyhelper/autosearch",
               &flutter::StandardMethodCodec::GetInstance()) {
  WNDCLASSW window_class{};
  window_class.lpfnWndProc = DispatcherProc;
  window_class.hInstance = ::GetModuleHandleW(nullptr);
  window_class.lpszClassName = kDispatchWindowClass;
  ::RegisterClassW(&window_class);
  dispatcher_window_ = ::CreateWindowExW(
      0, kDispatchWindowClass, L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr,
      ::GetModuleHandleW(nullptr), this);

  channel_.SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleCall(call, std::move(result));
      });

  worker_ = std::thread(&WindowOcrBridge::WorkerLoop, this);
}

WindowOcrBridge::~WindowOcrBridge() {
  channel_.SetMethodCallHandler(
      flutter::MethodCallHandler<flutter::EncodableValue>());
  {
    std::lock_guard<std::mutex> lock(queue_mutex_);
    shutting_down_ = true;
  }
  queue_cv_.notify_all();
  if (worker_.joinable()) worker_.join();
  if (dispatcher_window_ != nullptr) {
    ::DestroyWindow(dispatcher_window_);
    dispatcher_window_ = nullptr;
  }
}

void WindowOcrBridge::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "requestAccess") {
    // Windows 桌面截屏不需要单独授权。
    result->Success(flutter::EncodableValue(true));
  } else if (method == "openSettings") {
    result->Success();
  } else if (method == "listWindows") {
    result->Success(flutter::EncodableValue(ListWindows()));
  } else if (method == "ocrWindow") {
    EnqueueOcr(call.arguments(), std::move(result));
  } else {
    result->NotImplemented();
  }
}

flutter::EncodableList WindowOcrBridge::ListWindows() {
  WindowEnumContext context;
  context.own_pid = ::GetCurrentProcessId();
  ::EnumWindows(EnumWindowsCallback, reinterpret_cast<LPARAM>(&context));
  return std::move(context.windows);
}

void WindowOcrBridge::EnqueueOcr(
    const flutter::EncodableValue* arguments,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* args_map = arguments == nullptr ? nullptr : ValueAsMap(*arguments);
  const int64_t window_id =
      args_map == nullptr ? 0 : MapInt(*args_map, "windowId", 0);
  if (window_id == 0) {
    result->Error("bad_args", "缺少窗口 id");
    return;
  }

  OcrRequest request;
  request.hwnd = reinterpret_cast<HWND>(static_cast<intptr_t>(window_id));
  request.need_image = args_map != nullptr && MapBool(*args_map, "needImage", false);
  request.result = std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
      result.release());
  {
    std::lock_guard<std::mutex> lock(queue_mutex_);
    if (shutting_down_) {
      request.result->Error("capture_failed", "窗口服务正在关闭");
      return;
    }
    queue_.push_back(std::move(request));
  }
  queue_cv_.notify_one();
}

void WindowOcrBridge::WorkerLoop() {
  bool apartment_ready = false;
  try {
    winrt::init_apartment(winrt::apartment_type::multi_threaded);
    apartment_ready = true;
  } catch (...) {
    apartment_ready = false;
  }

  for (;;) {
    OcrRequest request;
    {
      std::unique_lock<std::mutex> lock(queue_mutex_);
      queue_cv_.wait(lock,
                     [this]() { return shutting_down_ || !queue_.empty(); });
      if (shutting_down_ && queue_.empty()) break;
      request = std::move(queue_.front());
      queue_.pop_front();
    }

    bool ok = false;
    flutter::EncodableList lines;
    int width = 0;
    int height = 0;
    std::vector<uint8_t> pixels;
    PreviewImage preview;
    if (CaptureWindow(request.hwnd, &width, &height, &pixels)) {
      if (apartment_ready) {
        RecognizePixels(pixels, width, height, &lines);
      }
      if (request.need_image) {
        preview = DownscaleToRgba(pixels, width, height);
      }
      ok = true;
    }

    auto result = request.result;
    PostToPlatformThread([result, ok, width, height, lines = std::move(lines),
                          preview = std::move(preview)]() mutable {
      if (!ok) {
        result->Error("capture_failed", "无法截取该窗口");
        return;
      }
      flutter::EncodableMap payload;
      payload[flutter::EncodableValue("width")] = flutter::EncodableValue(width);
      payload[flutter::EncodableValue("height")] = flutter::EncodableValue(height);
      payload[flutter::EncodableValue("lines")] =
          flutter::EncodableValue(std::move(lines));
      if (preview.width > 0 && preview.height > 0) {
        flutter::EncodableMap image;
        image[flutter::EncodableValue("width")] = flutter::EncodableValue(preview.width);
        image[flutter::EncodableValue("height")] = flutter::EncodableValue(preview.height);
        image[flutter::EncodableValue("rgba")] =
            flutter::EncodableValue(std::move(preview.rgba));
        payload[flutter::EncodableValue("image")] = flutter::EncodableValue(std::move(image));
      }
      result->Success(flutter::EncodableValue(std::move(payload)));
    });
  }
}

void WindowOcrBridge::PostToPlatformThread(std::function<void()> callback) {
  if (dispatcher_window_ == nullptr) return;
  auto* payload = new std::function<void()>(std::move(callback));
  if (::PostMessageW(dispatcher_window_, kDispatchMessage, 0,
                     reinterpret_cast<LPARAM>(payload)) == FALSE) {
    delete payload;
  }
}

LRESULT CALLBACK WindowOcrBridge::DispatcherProc(HWND hwnd,
                                                 UINT message,
                                                 WPARAM wparam,
                                                 LPARAM lparam) {
  if (message == kDispatchMessage) {
    auto* callback = reinterpret_cast<std::function<void()>*>(lparam);
    if (callback != nullptr) {
      (*callback)();
      delete callback;
    }
    return 0;
  }
  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

}  // namespace mhxy
