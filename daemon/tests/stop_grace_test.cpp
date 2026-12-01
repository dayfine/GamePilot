// When the stop grace ends a daemon a signal did not: one check per rule. The
// stop flag stands in for the signal handler's; `expire` counts its calls
// instead of exiting.

#include "stop_grace.h"

#include <atomic>
#include <chrono>
#include <thread>

#include "check.h"

using namespace gamepilot;

namespace {

constexpr double kGraceMs = 100;

void sleep_ms(int ms) {
  std::this_thread::sleep_for(std::chrono::milliseconds(ms));
}

// Stopped and still running after the grace: expires once.
void check_stuck_daemon_expires() {
  std::atomic<bool> stop{false};
  std::atomic<int> expired{0};
  {
    const StopGrace grace(stop, kGraceMs, [&] { expired++; });
    stop.store(true);
    sleep_ms(400);
    CHECK(expired.load() == 1);
  }
  CHECK(expired.load() == 1);
}

// Stopped and finished within the grace: never expires.
void check_finished_in_time_never_expires() {
  std::atomic<bool> stop{false};
  std::atomic<int> expired{0};
  {
    const StopGrace grace(stop, kGraceMs, [&] { expired++; });
    stop.store(true);
    sleep_ms(10);
  }
  sleep_ms(200);
  CHECK(expired.load() == 0);
}

// Never stopped: the grace never starts, however long the daemon runs.
void check_no_signal_never_expires() {
  const std::atomic<bool> stop{false};
  std::atomic<int> expired{0};
  {
    const StopGrace grace(stop, kGraceMs, [&] { expired++; });
    sleep_ms(300);
  }
  CHECK(expired.load() == 0);
}

}  // namespace

int main() {
  check_stuck_daemon_expires();
  check_finished_in_time_never_expires();
  check_no_signal_never_expires();
  return TEST_RESULT();
}
