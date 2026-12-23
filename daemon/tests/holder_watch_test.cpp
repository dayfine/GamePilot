// When the holder watch stops the daemon: one check per rule. `alive` is a
// fake the test flips instead of a real process ending.

#include "holder_watch.h"

#include <atomic>
#include <chrono>
#include <cstdint>
#include <functional>
#include <thread>

#include "check.h"
#include "watch_registry.h"

using namespace gamepilot;

namespace {

constexpr double kPollMs = 20;
constexpr double kLongPollMs = 60000;
constexpr std::int64_t kHolder = 4242;

void sleep_ms(int ms) {
  std::this_thread::sleep_for(std::chrono::milliseconds(ms));
}

// Whether `done` holds within 10 s: a busy machine may run the watch's thread
// late.
bool soon(const std::function<bool()>& done) {
  const auto end = std::chrono::steady_clock::now() + std::chrono::seconds(10);
  while (!done() && std::chrono::steady_clock::now() < end) sleep_ms(5);
  return done();
}

// The holder dies: the stop flag is set.
void check_dead_holder_stops() {
  std::atomic<bool> stop{false};
  std::atomic<bool> holder_up{true};
  const HolderWatch watch(stop, kHolder, kPollMs,
                          [&](std::int64_t) { return holder_up.load(); });
  sleep_ms(100);
  CHECK(!stop.load());
  holder_up.store(false);
  CHECK(soon([&] { return stop.load(); }));
}

// The pid asked about is the holder's.
void check_asks_about_holder() {
  std::atomic<bool> stop{false};
  std::atomic<std::int64_t> asked{0};
  {
    const HolderWatch watch(stop, kHolder, kPollMs, [&](std::int64_t pid) {
      asked.store(pid);
      return true;
    });
    CHECK(soon([&] { return asked.load() == kHolder; }));
  }
}

// A daemon that ends first stops the watch at once, the stop flag untouched.
void check_ends_with_daemon() {
  std::atomic<bool> stop{false};
  const auto start = std::chrono::steady_clock::now();
  {
    const HolderWatch watch(stop, kHolder, kLongPollMs,
                            [](std::int64_t) { return true; });
  }
  const auto took = std::chrono::steady_clock::now() - start;
  CHECK(took < std::chrono::seconds(5));
  CHECK(!stop.load());
}

// With no `alive` given, a real process: this one is alive, so no stop.
void check_live_process_keeps_running() {
  std::atomic<bool> stop{false};
  {
    const HolderWatch watch(stop, own_pid(), kPollMs);
    sleep_ms(100);
  }
  CHECK(!stop.load());
}

}  // namespace

int main() {
  check_dead_holder_stops();
  check_asks_about_holder();
  check_ends_with_daemon();
  check_live_process_keeps_running();
  return TEST_RESULT();
}
