// Ends the daemon when a stop signal does not: once `stop` is set (SIGTERM,
// SIGINT), the daemon has `grace_ms` to finish on its own, then `expire` runs
// (the daemon logs why and exits at once). A loop that is stuck in a call that
// never returns would otherwise ignore the signal: a controller board that
// stops answering (its link logging checksum mismatches) leaves its command
// queue full, and the next press blocks in send_state (board_session.h) with
// no timeout, keep-awake's included (console B, 2026-12-01: SIGTERM ignored
// for 15+ s). The holder's stop (Daemon_process.terminate) sends SIGKILL 5 s
// after SIGTERM, so the grace is shorter than that.

#pragma once

#include <atomic>
#include <condition_variable>
#include <functional>
#include <mutex>
#include <thread>

namespace gamepilot {

constexpr double kStopGraceMs = 3000;

class StopGrace {
 public:
  // Starts watching `stop`, which must outlive this.
  StopGrace(const std::atomic<bool>& stop, double grace_ms,
            std::function<void()> expire);
  // The daemon finished: `expire` never runs after this returns.
  ~StopGrace();
  StopGrace(const StopGrace&) = delete;
  StopGrace& operator=(const StopGrace&) = delete;

 private:
  void watch();

  const std::atomic<bool>& stop_;
  double grace_ms_;
  std::function<void()> expire_;
  std::mutex lock_;
  std::condition_variable done_cv_;
  bool done_ = false;
  std::thread thread_;
};

}  // namespace gamepilot
