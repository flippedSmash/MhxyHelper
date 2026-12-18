#ifndef RUNNER_INPUT_PLAYBACK_H_
#define RUNNER_INPUT_PLAYBACK_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace mhxy {

// 通道 `mhxyhelper/playback` 的 Windows 实现：后台线程按录制时间轴通过
// SendInput 回放键鼠与文字，`stop` 可随时取消尚未执行的步骤。
class InputPlayback {
 public:
  explicit InputPlayback(flutter::BinaryMessenger* messenger);
  ~InputPlayback();

  InputPlayback(const InputPlayback&) = delete;
  InputPlayback& operator=(const InputPlayback&) = delete;

 private:
  struct PlaybackStep {
    std::string type;
    std::string key;
    std::string text;
    double x = 0.0;
    double y = 0.0;
    std::string button;
    std::string direction;
    int amount = 1;
  };

  struct JobState {
    std::mutex mutex;
    std::condition_variable cv;
    std::atomic<bool> cancelled{false};
  };

  void HandleCall(const flutter::MethodCall<flutter::EncodableValue>& call,
                  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  bool StartPlayback(const flutter::EncodableValue* args);
  void Stop();

  void RunJob(std::shared_ptr<JobState> job,
              std::vector<PlaybackStep> steps,
              std::vector<int64_t> offsets);
  static void DispatchStep(const PlaybackStep& step,
                           const std::atomic<bool>& cancelled);
  static void SendCombo(const std::string& combo);
  static void SendText(const std::string& text,
                       const std::atomic<bool>& cancelled);
  static void SendClick(double virtual_x,
                        double virtual_y,
                        const std::string& button,
                        const std::atomic<bool>& cancelled);
  static void SendScroll(const std::string& direction, int amount);

  flutter::MethodChannel<flutter::EncodableValue> channel_;
  std::mutex worker_mutex_;
  std::shared_ptr<JobState> active_job_;
  std::thread worker_;
};

}  // namespace mhxy

#endif  // RUNNER_INPUT_PLAYBACK_H_
