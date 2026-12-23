// Backend for a Switch: a frame source (capture card or recorded video) and a
// PABotBase2 board as a Pro Controller. Live, not lockstep: a capture thread
// reads frames at the source's rate, stamps each with a seq and the daemon
// clock, and pushes it into the FrameRing; the server thread takes frames from
// the ring (next_frame) and sends inputs (queue_keys).
//
// What each thread touches: the capture thread owns the source and its
// heartbeat; the server thread owns the current frame and the controller. The
// ring is all they share.

#pragma once

#include <atomic>
#include <cstdint>
#include <memory>
#include <thread>

#include "backend.h"
#include "board_session.h"
#include "clock.h"
#include "frame_ring.h"
#include "video_capture.h"

namespace gamepilot {

struct SwitchOptions {
  // Where the game picture sits in the frame: by default the GBA picture in
  // the Switch's GBA app (viewport.h).
  Viewport viewport = nso_gba_viewport();
  std::size_t ring_capacity = 8;
  // A source that can_recover() is reopened when no picture has come for this
  // long, and again each time this long passes without one. Under a third of
  // the 10 s after which a program gives the capture up as stalled.
  double reopen_after_ms = 3000;
};

class SwitchBackend : public Backend {
 public:
  // Reads the first frame (for the frame size) and starts the capture thread.
  // Throws BackendError if the source gives no frame.
  SwitchBackend(std::unique_ptr<FrameSource> source,
                BoardSession& controller, const Clock& clock,
                SwitchOptions options);
  ~SwitchBackend() override;

  const BackendInfo& info() const override { return info_; }
  std::int64_t seq() const override { return current_.seq; }
  cv::Mat frame() override { return current_.image; }

  // Inputs are timed in wall time here: set_keys holds `mask` for one frame.
  void set_keys(KeyMask mask) override;
  std::int64_t step() override;
  std::int64_t load_state(const std::string& path) override;
  std::int64_t save_state(const std::string& path) override;
  void release() override;

  std::optional<FrameStamp> next_frame(double timeout_ms) override;
  void queue_keys(KeyMask mask, const Sticks& sticks, double ms) override;
  void drop_queued_keys() override;
  void replace_queued_keys() override;
  BackendHealth health() const override;
  // On the server's thread, as info() is read.
  void set_viewport(const Viewport& viewport) override {
    info_.viewport = viewport;
  }

 private:
  void capture_loop();
  // After a failed read: reads on, reopening the source every
  // reopen_after_ms, until a picture is in `image`. False when the source has
  // ended or the backend is stopping. Logs one line when it starts and one
  // when it ends.
  bool read_after_failure(cv::Mat& image);

  std::unique_ptr<FrameSource> source_;
  BoardSession& controller_;
  const Clock& clock_;
  BackendInfo info_;
  FrameRing ring_;
  double reopen_after_ms_;
  CapturedFrame current_;
  std::int64_t gaps_ = 0;
  std::int64_t gap_frames_ = 0;

  // The capture thread's heartbeat: last frame captured and when.
  std::atomic<std::int64_t> captured_seq_{0};
  std::atomic<double> captured_t_ms_{0};
  std::atomic<bool> stop_{false};
  std::thread capture_thread_;
};

}  // namespace gamepilot
