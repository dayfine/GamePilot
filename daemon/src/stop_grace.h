// Ends the daemon when a stop signal does not: once `stop` is set (SIGTERM,
// SIGINT), the daemon has `grace_ms` to finish on its own, then `expire` runs
// (the daemon logs why and exits at once). A loop stuck in a blocking call
// (such as send_state in board_session.h when a controller board stops
// answering and its command queue fills) would otherwise ignore the signal.
// The holder's stop (Daemon_process.terminate) sends SIGKILL 5 s after
// SIGTERM, so the grace period is shorter than that.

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
