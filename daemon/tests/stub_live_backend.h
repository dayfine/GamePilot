// A stub live backend and a line client, for tests that run a Server on a
// thread and talk to it over its port (input_record_test, run_scope_test).

#pragma once

#include <algorithm>
#include <chrono>
#include <opencv2/core.hpp>
#include <string>
#include <string_view>
#include <thread>

#include "backend.h"
#include "check.h"
#include "clock.h"
#include "net.h"

namespace gamepilot::test {

// Minimal live backend for Server recording tests: produces 64x48 frames at
// ~60 Hz and accepts queued inputs.
class StubLiveBackend : public Backend {
 public:
  explicit StubLiveBackend(const Clock& clock) : clock_(clock) {
    info_.kind = "switch";
    info_.frame_rate = 60;
    info_.width = 64;
    info_.height = 48;
    info_.timing = Timing::kLive;
    info_.takes_input = true;
    frame_ = cv::Mat(48, 64, CV_8UC3, cv::Scalar(40, 80, 120));
  }

  const BackendInfo& info() const override { return info_; }
  std::int64_t seq() const override { return seq_; }
  void set_keys(KeyMask) override {}
  std::int64_t step() override { return ++seq_; }
  cv::Mat frame() override { return frame_; }
  std::int64_t load_state(const std::string&) override { return seq_; }
  std::int64_t save_state(const std::string&) override { return seq_; }
  void release() override {}
  void queue_keys(KeyMask, const Sticks&, double) override {}
  void drop_queued_keys() override {}
  void replace_queued_keys() override {}
  void set_viewport(const Viewport& viewport) override {
    info_.viewport = viewport;
  }

  std::optional<FrameStamp> next_frame(double timeout_ms) override {
    const int sleep_ms =
        static_cast<int>(std::clamp(timeout_ms, 1.0, 10.0));
    std::this_thread::sleep_for(std::chrono::milliseconds(sleep_ms));
    seq_++;
    return FrameStamp{seq_, clock_.now_ms()};
  }

 private:
  const Clock& clock_;
  BackendInfo info_;
  cv::Mat frame_;
  std::int64_t seq_ = 0;
};

inline void send_line(Socket& socket, const std::string& json) {
  CHECK(socket.send_all(json + "\n"));
}

inline std::string read_line(Socket& socket, LineBuffer& buffer) {
  for (int i = 0; i < 400; i++) {
    if (auto line = buffer.next_line()) {
      return *line;
    }
    const auto readable = poll_readable({&socket}, 20);
    if (!readable[0]) {
      continue;
    }
    auto data = socket.receive_some();
    CHECK(data.has_value());
    buffer.append(*data);
  }
  CHECK(false);
  return {};
}

inline std::string read_until(Socket& socket, LineBuffer& buffer,
                       std::string_view needle) {
  for (int i = 0; i < 400; i++) {
    const std::string line = read_line(socket, buffer);
    if (line.find(needle) != std::string::npos) {
      return line;
    }
  }
  CHECK(false);
  return {};
}

}  // namespace gamepilot::test
