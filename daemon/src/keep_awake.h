// Keeps an idle console awake: after `idle_ms` with no input, the daemon
// presses a harmless key (the right-stick nudge by default) as a batch of its
// own. It never
// presses while a client's batch is queued or running, while a client holds
// the input lease (input_lease.h), nor within `idle_ms` of a client's submit,
// so it cannot land inside a program's or a person's input.
//
// The rule is here, the press is the server's: it asks `due` each loop pass
// and, when it says yes, submits the press and calls `pressed`.

#pragma once

#include <string>
#include <string_view>
#include <vector>

#include "backend.h"
#include "schedule.h"

namespace gamepilot {

// A brief vertical right-stick nudge (up then down, Switch only) that prevents
// screen dimming without pressing menu/dialogue buttons or rotating the
// horizontal camera angle. A backend with no right stick (mGBA) presses
// nothing for it.
constexpr std::string_view kRightStickKey = "RStickNudge";

// The keep-awake input: a button, or kRightStickKey. The nudge is the
// default: B crouches on foot in Scarlet/Violet and backs out of PLZA's
// menus, so a button is pressed only when asked for (--keepawake-key,
// keepawake.set).
struct KeepAwakeOptions {
  double idle_ms = 0;  // 0 = off
  std::string key = std::string(kRightStickKey);
};

// The longest idle time keep-awake takes, from the command line or
// keepawake.set.
constexpr long kMaxKeepAwakeS = 24 * 3600;

// Whether `key` names a keep-awake key: a button, or kRightStickKey.
bool keep_awake_key(const std::string& key);

// The keep-awake press's batch id: its batch_done is not sent to a client.
constexpr std::string_view kKeepAwakeBatch = "daemon.keepawake";

// How long the key is held, then released before anything else runs.
constexpr double kKeepAwakeHoldMs = 80;
constexpr double kKeepAwakeCooldownMs = 200;

class KeepAwake {
 public:
  // `now_ms` counts as the last input: a daemon that just started waits a
  // whole `idle_ms` first.
  KeepAwake(KeepAwakeOptions options, double now_ms);

  bool on() const { return options_.idle_ms > 0; }
  const std::string& key() const { return options_.key; }
  const KeepAwakeOptions& options() const { return options_; }

  // A new setting from the console's holder (keepawake.set): the window
  // starts again at `now_ms`, so turning it on never presses at once.
  void set(KeepAwakeOptions options, double now_ms);
  double idle_ms(double now_ms) const { return now_ms - last_input_ms_; }

  // A client submitted (or cancelled), or a batch is still queued or running.
  void input(double now_ms);

  // Whether to press now: on, no batch queued or running, no lease held, and
  // `idle_ms` since the last input or press.
  bool due(double now_ms, bool batch_pending, bool lease_held) const;

  // The press was submitted: the next one is `idle_ms` from now.
  void pressed(double now_ms) { last_input_ms_ = now_ms; }

  // The press as a batch's commands.
  std::vector<InputCommand> press() const;

 private:
  KeepAwakeOptions options_;
  double last_input_ms_ = 0;
};

}  // namespace gamepilot
