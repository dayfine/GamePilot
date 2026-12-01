#include "stop_grace.h"

#include <chrono>
#include <utility>

namespace gamepilot {

namespace {

// How often the watcher looks at the stop flag: a signal handler can only set
// an atomic, so it cannot wake the watcher.
constexpr auto kPoll = std::chrono::milliseconds(50);

}  // namespace

StopGrace::StopGrace(const std::atomic<bool>& stop, double grace_ms,
                     std::function<void()> expire)
    : stop_(stop), grace_ms_(grace_ms), expire_(std::move(expire)) {
  thread_ = std::thread([this] { watch(); });
}

StopGrace::~StopGrace() {
  {
    std::lock_guard<std::mutex> guard(lock_);
    done_ = true;
  }
  done_cv_.notify_all();
  thread_.join();
}

void StopGrace::watch() {
  std::unique_lock<std::mutex> guard(lock_);
  while (!done_ && !stop_.load()) {
    done_cv_.wait_for(guard, kPoll);
  }
  if (done_) {
    return;
  }
  const auto grace = std::chrono::duration<double, std::milli>(grace_ms_);
  if (done_cv_.wait_for(guard, grace, [this] { return done_; })) {
    return;
  }
  expire_();
}

}  // namespace gamepilot
