// Ends the daemon when the process that holds it dies
// (docs/design/Console-Watch-Session.md, "Orphans and crashes"): started with
// --holder-pid PID, the daemon looks at that process every second and, once it
// is gone, sets the stop flag a signal would set, so the daemon releases every
// button and exits as on SIGTERM (within the stop grace, stop_grace.h). A run
// or session killed hard then leaves no daemon holding the controller board,
// the capture card and the watch port.

#pragma once

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <functional>
#include <mutex>
#include <thread>

namespace gamepilot {

constexpr double kHolderPollMs = 1000;

class HolderWatch {
 public:
  // Starts looking at `pid` every `poll_ms` through `alive` (default
  // watch_registry.h's process_alive); sets `stop`, which must outlive this,
  // once `alive` says it is gone.
  HolderWatch(std::atomic<bool>& stop, std::int64_t pid, double poll_ms,
              std::function<bool(std::int64_t)> alive = {});
  ~HolderWatch();
  HolderWatch(const HolderWatch&) = delete;
  HolderWatch& operator=(const HolderWatch&) = delete;

 private:
  void watch();

  std::atomic<bool>& stop_;
  std::int64_t pid_;
  double poll_ms_;
  std::function<bool(std::int64_t)> alive_;
  std::mutex lock_;
  std::condition_variable done_cv_;
  bool done_ = false;
  std::thread thread_;
};

}  // namespace gamepilot
