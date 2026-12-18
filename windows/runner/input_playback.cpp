#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include "input_playback.h"

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <chrono>
#include <utility>

#include "native_bridge_utils.h"

namespace mhxy {

namespace {

struct ModifierState {
  bool ctrl = false;
  bool alt = false;
  bool shift = false;
  bool meta = false;
};

WORD KeyNameToVk(const std::string& name) {
  static const std::pair<const char*, WORD> kKeys[] = {
      {"Enter", VK_RETURN},       {"Tab", VK_TAB},
      {"Space", VK_SPACE},        {"Backquote", VK_OEM_3},
      {"Backspace", VK_BACK},     {"Escape", VK_ESCAPE},
      {"Home", VK_HOME},          {"End", VK_END},
      {"PageUp", VK_PRIOR},       {"PageDown", VK_NEXT},
      {"Delete", VK_DELETE},      {"Insert", VK_INSERT},
      {"ArrowLeft", VK_LEFT},     {"ArrowRight", VK_RIGHT},
      {"ArrowUp", VK_UP},         {"ArrowDown", VK_DOWN},
      {"Minus", VK_OEM_MINUS},    {"Equal", VK_OEM_PLUS},
      {"BracketLeft", VK_OEM_4},  {"BracketRight", VK_OEM_6},
      {"Quote", VK_OEM_7},        {"Semicolon", VK_OEM_1},
      {"Backslash", VK_OEM_5},    {"Comma", VK_OEM_COMMA},
      {"Period", VK_OEM_PERIOD},  {"Slash", VK_OEM_2},
      {"F1", VK_F1},              {"F2", VK_F2},
      {"F3", VK_F3},              {"F4", VK_F4},
      {"F5", VK_F5},              {"F6", VK_F6},
      {"F7", VK_F7},              {"F8", VK_F8},
      {"F9", VK_F9},              {"F10", VK_F10},
      {"F11", VK_F11},            {"F12", VK_F12},
  };
  if (name.size() == 1) {
    const char ch = name[0];
    if (ch >= 'A' && ch <= 'Z') return static_cast<WORD>(ch);
    if (ch >= 'a' && ch <= 'z') return static_cast<WORD>(ch - 'a' + 'A');
    if (ch >= '0' && ch <= '9') return static_cast<WORD>(ch);
  }
  for (const auto& entry : kKeys) {
    if (name == entry.first) return entry.second;
  }
  return 0;
}

void SendVirtualKey(WORD vk, bool key_up) {
  INPUT input{};
  input.type = INPUT_KEYBOARD;
  input.ki.wVk = vk;
  input.ki.wScan = static_cast<WORD>(::MapVirtualKeyW(vk, MAPVK_VK_TO_VSC));
  input.ki.dwFlags = key_up ? KEYEVENTF_KEYUP : 0;
  ::SendInput(1, &input, sizeof(INPUT));
}

void SendMouseButton(DWORD down_flag, DWORD up_flag, int hold_ms) {
  INPUT down{};
  down.type = INPUT_MOUSE;
  down.mi.dwFlags = down_flag;
  ::SendInput(1, &down, sizeof(INPUT));
  ::Sleep(hold_ms);
  INPUT up{};
  up.type = INPUT_MOUSE;
  up.mi.dwFlags = up_flag;
  ::SendInput(1, &up, sizeof(INPUT));
}

}  // namespace

InputPlayback::InputPlayback(flutter::BinaryMessenger* messenger)
    : channel_(messenger,
               "mhxyhelper/playback",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleCall(call, std::move(result));
      });
}

InputPlayback::~InputPlayback() {
  channel_.SetMethodCallHandler(
      flutter::MethodCallHandler<flutter::EncodableValue>());
  Stop();
}

void InputPlayback::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "requestAccess") {
    // Windows 使用 SendInput，不需要额外系统授权。
    result->Success(flutter::EncodableValue(true));
  } else if (method == "play") {
    result->Success(flutter::EncodableValue(StartPlayback(call.arguments())));
  } else if (method == "stop") {
    Stop();
    result->Success();
  } else {
    result->NotImplemented();
  }
}

bool InputPlayback::StartPlayback(const flutter::EncodableValue* args) {
  const auto* map = args == nullptr ? nullptr : ValueAsMap(*args);
  if (map == nullptr) return false;

  const auto steps_it = map->find(flutter::EncodableValue("steps"));
  const auto offsets_it = map->find(flutter::EncodableValue("offsets"));
  if (steps_it == map->end() || offsets_it == map->end()) return false;

  const auto* raw_steps = ValueAsList(steps_it->second);
  const auto* raw_offsets = ValueAsList(offsets_it->second);
  if (raw_steps == nullptr || raw_offsets == nullptr) return false;
  if (raw_steps->size() != raw_offsets->size()) return false;

  std::vector<PlaybackStep> steps;
  steps.reserve(raw_steps->size());
  for (const auto& item : *raw_steps) {
    const auto* step_map = ValueAsMap(item);
    if (step_map == nullptr) continue;
    PlaybackStep step;
    step.type = MapString(*step_map, "type");
    step.key = MapString(*step_map, "key");
    step.text = MapString(*step_map, "text");
    step.x = MapDouble(*step_map, "x");
    step.y = MapDouble(*step_map, "y");
    step.button = MapString(*step_map, "button", "left");
    step.direction = MapString(*step_map, "direction", "down");
    step.amount = static_cast<int>(MapInt(*step_map, "amount", 1));
    steps.push_back(std::move(step));
  }

  std::vector<int64_t> offsets;
  offsets.reserve(raw_offsets->size());
  for (const auto& item : *raw_offsets) {
    offsets.push_back(ValueInt(item));
  }
  if (offsets.size() != steps.size()) return false;

  Stop();

  auto job = std::make_shared<JobState>();
  std::lock_guard<std::mutex> lock(worker_mutex_);
  active_job_ = job;
  worker_ = std::thread([this, job, steps = std::move(steps),
                         offsets = std::move(offsets)]() mutable {
    RunJob(std::move(job), std::move(steps), std::move(offsets));
  });
  return true;
}

void InputPlayback::Stop() {
  std::shared_ptr<JobState> job;
  std::thread worker;
  {
    std::lock_guard<std::mutex> lock(worker_mutex_);
    job = active_job_;
    active_job_.reset();
    if (worker_.joinable()) worker = std::move(worker_);
  }
  if (job) {
    job->cancelled.store(true);
    job->cv.notify_all();
  }
  if (worker.joinable()) worker.join();
}

void InputPlayback::RunJob(std::shared_ptr<JobState> job,
                           std::vector<PlaybackStep> steps,
                           std::vector<int64_t> offsets) {
  const auto start = std::chrono::steady_clock::now();
  for (size_t i = 0; i < steps.size(); ++i) {
    if (job->cancelled.load()) return;
    const int64_t delay_ms = offsets[i] > 0 ? offsets[i] : 0;
    const auto deadline = start + std::chrono::milliseconds(delay_ms);
    std::unique_lock<std::mutex> lock(job->mutex);
    if (job->cv.wait_until(lock, deadline,
                           [&job]() { return job->cancelled.load(); })) {
      return;
    }
    lock.unlock();
    DispatchStep(steps[i], job->cancelled);
  }
}

void InputPlayback::DispatchStep(const PlaybackStep& step,
                                 const std::atomic<bool>& cancelled) {
  if (cancelled.load()) return;
  if (step.type == "key") {
    SendCombo(step.key);
  } else if (step.type == "text") {
    SendText(step.text, cancelled);
  } else if (step.type == "click") {
    SendClick(step.x, step.y, step.button, cancelled);
  } else if (step.type == "scroll") {
    SendScroll(step.direction, step.amount);
  }
}

void InputPlayback::SendCombo(const std::string& combo) {
  ModifierState modifiers;
  std::string primary;
  size_t start = 0;
  while (start <= combo.size()) {
    const size_t plus = combo.find('+', start);
    std::string token = combo.substr(
        start, plus == std::string::npos ? std::string::npos : plus - start);
    while (!token.empty() && (token.front() == ' ' || token.front() == '\t')) {
      token.erase(token.begin());
    }
    while (!token.empty() && (token.back() == ' ' || token.back() == '\t')) {
      token.pop_back();
    }
    if (!token.empty()) {
      if (token == "Ctrl") {
        modifiers.ctrl = true;
      } else if (token == "Alt") {
        modifiers.alt = true;
      } else if (token == "Shift") {
        modifiers.shift = true;
      } else if (token == "Meta") {
        modifiers.meta = true;
      } else {
        primary = token;
      }
    }
    if (plus == std::string::npos) break;
    start = plus + 1;
  }

  const WORD vk = KeyNameToVk(primary);
  if (vk == 0) return;

  std::vector<WORD> modifier_keys;
  if (modifiers.ctrl) modifier_keys.push_back(VK_LCONTROL);
  if (modifiers.alt) modifier_keys.push_back(VK_LMENU);
  if (modifiers.shift) modifier_keys.push_back(VK_LSHIFT);
  if (modifiers.meta) modifier_keys.push_back(VK_LWIN);

  for (const WORD modifier : modifier_keys) {
    SendVirtualKey(modifier, false);
    ::Sleep(8);
  }
  SendVirtualKey(vk, false);
  ::Sleep(35);
  SendVirtualKey(vk, true);
  for (auto it = modifier_keys.rbegin(); it != modifier_keys.rend(); ++it) {
    ::Sleep(8);
    SendVirtualKey(*it, true);
  }
}

void InputPlayback::SendText(const std::string& text,
                             const std::atomic<bool>& cancelled) {
  const std::wstring wide = Utf8ToWide(text);
  for (size_t i = 0; i < wide.size(); ++i) {
    if (cancelled.load()) return;
    std::wstring code_units(1, wide[i]);
    if (wide[i] >= 0xD800 && wide[i] <= 0xDBFF && i + 1 < wide.size() &&
        wide[i + 1] >= 0xDC00 && wide[i + 1] <= 0xDFFF) {
      code_units.push_back(wide[i + 1]);
      ++i;
    }
    std::vector<INPUT> down_inputs(code_units.size());
    for (size_t j = 0; j < code_units.size(); ++j) {
      down_inputs[j].type = INPUT_KEYBOARD;
      down_inputs[j].ki.wScan = code_units[j];
      down_inputs[j].ki.dwFlags = KEYEVENTF_UNICODE;
    }
    ::SendInput(static_cast<UINT>(down_inputs.size()), down_inputs.data(),
                sizeof(INPUT));
    ::Sleep(12);
    for (auto& input : down_inputs) {
      input.ki.dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP;
    }
    ::SendInput(static_cast<UINT>(down_inputs.size()), down_inputs.data(),
                sizeof(INPUT));
    ::Sleep(8);
  }
}

void InputPlayback::SendClick(double virtual_x,
                              double virtual_y,
                              const std::string& button,
                              const std::atomic<bool>& cancelled) {
  const int screen_width = ::GetSystemMetrics(SM_CXSCREEN);
  const int screen_height = ::GetSystemMetrics(SM_CYSCREEN);
  if (screen_width <= 1 || screen_height <= 1) return;

  const double fx = std::clamp(virtual_x / 1920.0, 0.0, 1.0);
  const double fy = std::clamp(virtual_y / 1080.0, 0.0, 1.0);
  const LONG abs_x = static_cast<LONG>(fx * 65535.0 + 0.5);
  const LONG abs_y = static_cast<LONG>(fy * 65535.0 + 0.5);

  INPUT move{};
  move.type = INPUT_MOUSE;
  move.mi.dx = abs_x;
  move.mi.dy = abs_y;
  move.mi.dwFlags = MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE;
  ::SendInput(1, &move, sizeof(INPUT));
  ::Sleep(15);
  if (cancelled.load()) return;

  if (button == "right") {
    SendMouseButton(MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP, 30);
  } else if (button == "double") {
    for (int click = 0; click < 2; ++click) {
      if (cancelled.load()) return;
      SendMouseButton(MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP, 20);
      if (click == 0) ::Sleep(60);
    }
  } else {
    SendMouseButton(MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP, 30);
  }
}

void InputPlayback::SendScroll(const std::string& direction, int amount) {
  const int lines = std::clamp(amount, 1, 10);
  const LONG delta = (direction == "up" ? 1 : -1) * lines * WHEEL_DELTA;
  INPUT wheel{};
  wheel.type = INPUT_MOUSE;
  wheel.mi.dwFlags = MOUSEEVENTF_WHEEL;
  wheel.mi.mouseData = static_cast<DWORD>(delta);
  ::SendInput(1, &wheel, sizeof(INPUT));
}

}  // namespace mhxy
