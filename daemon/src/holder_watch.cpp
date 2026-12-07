#include "holder_watch.h"

#include <chrono>
#include <cstdio>
#include <utility>

#include "watch_registry.h"

namespace gamepilot {

HolderWatch::HolderWatch(std::atomic<bool>& stop, std::int64_t pid,
                         double poll_ms,
                         std::function<bool(std::int64_t)> alive)
    : stop_(stop),
      pid_(pid),
      poll_ms_(poll_ms),
      alive_(alive ? std::move(alive) : process_alive) {
  thread_ = std::thread([this] { watch(); });
}

HolderWatch::~HolderWatch() {
  {
    std::lock_guard<std::mutex> guard(lock_);
    done_ = true;
  }
  done_cv_.notify_all();
  thread_.join();
}

void HolderWatch::watch() {
  const auto poll = std::chrono::duration<double, std::milli>(poll_ms_);
  std::unique_lock<std::mutex> guard(lock_);
  while (!done_cv_.wait_for(guard, poll, [this] { return done_; })) {
    if (!alive_(pid_)) {
      std::fprintf(stderr, "daemon: holder (pid %lld) is gone; stopping\n",
                   static_cast<long long>(pid_));
      stop_.store(true);
      return;
    }
  }
}

}  // namespace gamepilot
