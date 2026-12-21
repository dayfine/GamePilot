// Unit tests for daemon CLI flag parsing and validation (cli_flags.h).

#include "cli_flags.h"

#include <initializer_list>
#include <optional>
#include <vector>

#include "check.h"
#include "keep_awake.h"

using namespace gamepilot;

namespace {

std::optional<Flags> parse(std::initializer_list<const char*> args) {
  std::vector<const char*> argv;
  argv.reserve(args.size() + 1);
  argv.push_back("gamepilot_daemon");
  for (const char* arg : args) {
    argv.push_back(arg);
  }
  return parse_flags(static_cast<int>(argv.size()), argv.data());
}

void check_version_and_hub() {
  const auto ver = parse({"--version"});
  CHECK(ver.has_value() && ver->version);
  CHECK(!parse({"--version", "--hub"}).has_value());
  CHECK(!parse({"--version", "--backend", "mgba"}).has_value());
  const auto list = parse({"--list-captures"});
  CHECK(list.has_value() && list->list_captures);
  CHECK(!parse({"--list-captures", "--version"}).has_value());
  CHECK(!parse({"--list-captures", "--backend", "switch"}).has_value());

  const auto hub = parse({"--hub", "--registry", "/tmp/watch", "--watch-port",
                          "47905", "--listen", "0.0.0.0"});
  CHECK(hub.has_value());
  if (hub) {
    CHECK(hub->hub);
    CHECK(hub->server.registry == "/tmp/watch");
    CHECK(hub->server.watch.has_value());
    if (hub->server.watch) {
      CHECK(hub->server.watch->port == 47905);
      CHECK(hub->server.watch->listen == "0.0.0.0");
    }
  }
  CHECK(!parse({"--hub"}).has_value());
  CHECK(!parse({"--hub", "--registry", "/tmp/w", "--backend", "mgba"})
             .has_value());
}

void check_mgba() {
  const auto base = parse({"--backend", "mgba", "--mgba-port", "47810"});
  CHECK(base.has_value());
  if (base) {
    CHECK(base->backend == "mgba");
    CHECK(base->mgba_port == 47810);
    CHECK(base->server.port == 47900);
    CHECK(base->server.speed == 1);
    CHECK(!base->server.fast);
    CHECK(base->server.record == RecordMode::kOff);
    CHECK(base->server.record_max_bytes == 0);
    CHECK(base->server.keepawake.idle_ms == 0);
  }

  const auto custom =
      parse({"--backend", "mgba", "--mgba-port", "47810", "--port", "0",
             "--fast", "--speed", "2.5", "--session-log", "/tmp/s.jsonl",
             "--holder-pid", "1234"});
  CHECK(custom.has_value());
  if (custom) {
    CHECK(custom->server.port == 0);
    CHECK(custom->server.fast);
    CHECK(custom->server.speed == 2.5);
    CHECK(custom->server.log_path == "/tmp/s.jsonl");
    CHECK(custom->server.session_log);
    CHECK(custom->holder_pid == 1234);
  }

  CHECK(!parse({"--backend", "mgba"}).has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "0"}).has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810",
                "--set-controller-mode"})
             .has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--speed", "0.1"})
             .has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--speed", "17"})
             .has_value());
}

void check_switch() {
  const auto cap = parse({"--backend", "switch", "--capture", "/dev/video0",
                          "--serial", "/dev/ttyUSB0", "--set-controller-mode",
                          "--viewport", "native", "--log", "/tmp/wire.jsonl"});
  CHECK(cap.has_value());
  if (cap) {
    CHECK(cap->backend == "switch");
    CHECK(cap->capture == "/dev/video0");
    CHECK(cap->serial == "/dev/ttyUSB0");
    CHECK(cap->set_controller_mode);
    CHECK(cap->switch_options.viewport.game_width == 1920);
    CHECK(cap->switch_options.viewport.game_height == 1080);
    CHECK(cap->server.log_path == "/tmp/wire.jsonl");
    CHECK(!cap->server.session_log);
    CHECK(cap->server.record == RecordMode::kAlways);
    CHECK(cap->server.record_max_bytes == 0);
    CHECK(cap->server.keepawake.idle_ms == 180000);
  }

  const auto replay = parse({"--backend", "switch", "--replay", "clip.mp4",
                             "--viewport", "0.1,0.2,0.5,0.5"});
  CHECK(replay.has_value());
  if (replay) {
    CHECK(replay->replay == "clip.mp4");
    CHECK(replay->switch_options.viewport.picture.x == 0.1);
    CHECK(replay->switch_options.viewport.picture.w == 0.5);
  }

  // Board check: no capture or replay allowed.
  CHECK(parse({"--backend", "switch", "--board-check"}).has_value());
  CHECK(parse({"--backend", "switch", "--board-check", "--serial", "/dev/tty0",
               "--set-controller-mode"})
            .has_value());
  CHECK(!parse({"--backend", "switch", "--board-check", "--capture", "0"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--board-check", "--replay", "a.mp4"})
             .has_value());

  // Capture check: exactly one source, no serial or controller mode.
  CHECK(parse({"--backend", "switch", "--capture", "0", "--capture-check",
               "out.png"})
            .has_value());
  CHECK(parse({"--backend", "switch", "--replay", "a.mp4", "--capture-check",
               "out.png"})
            .has_value());
  CHECK(!parse({"--backend", "switch", "--capture-check", "out.png"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--capture-check",
                "out.png", "--serial", "/dev/tty0"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--capture-check",
                "out.png", "--set-controller-mode"})
             .has_value());

  // Source conflicts, speed, and bad viewport.
  CHECK(!parse({"--backend", "switch"}).has_value());
  // --capture-fourcc: four characters, with --capture only.
  const auto yuyv = parse({"--backend", "switch", "--capture", "/dev/video0",
                           "--capture-fourcc", "YUYV", "--capture-check",
                           "frame.png"});
  CHECK(yuyv.has_value());
  CHECK(yuyv->capture_fourcc == "YUYV");
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--capture-fourcc",
                "MJPEG"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--replay", "a.mp4", "--capture-fourcc",
                "YUYV"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--replay", "a.mp4"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--speed", "2"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--viewport", "bogus"})
             .has_value());
}

void check_view() {
  const auto by_pid =
      parse({"--backend", "view", "--window-pid", "42", "--window-title",
             "Preview", "--crop", "auto", "--stale-s", "15", "--name", "view-1",
             "--tail-log", "/tmp/other.log"});
  CHECK(by_pid.has_value());
  if (by_pid) {
    CHECK(by_pid->window.pid == 42);
    CHECK(by_pid->window.title == "Preview");
    CHECK(by_pid->view.find_crop);
    CHECK(by_pid->view.stale_after_ms == 15000);
    CHECK(by_pid->server.source == "window");
    CHECK(by_pid->server.name == "view-1");
    CHECK(by_pid->server.tail_log == "/tmp/other.log");
  }

  const auto by_app =
      parse({"--backend", "view", "--window-app", "/Applications/App.app",
             "--crop", "0.1,0.2,0.7,0.6", "--source", "custom"});
  CHECK(by_app.has_value());
  if (by_app) {
    CHECK(by_app->window.app_path == "/Applications/App.app");
    CHECK(!by_app->view.find_crop);
    CHECK(by_app->view.crop.has_value());
    CHECK(by_app->server.source == "custom");
  }

  const auto by_video = parse({"--backend", "view", "--replay", "clip.mp4"});
  CHECK(by_video.has_value());
  if (by_video) {
    CHECK(by_video->server.source == "video");
  }

  // Must have exactly one source and no console-driving options.
  CHECK(!parse({"--backend", "view"}).has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--replay", "a.mp4"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--window-app",
                "/App.app"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--capture", "0"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--serial",
                "/dev/0"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42",
                "--set-controller-mode"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--board-check"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--capture-check",
                "a.png"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--keepawake", "10"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--speed", "2"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--crop", "bad"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--stale-s", "0"})
             .has_value());
  CHECK(!parse({"--backend", "view", "--window-pid", "42", "--name", "../bad"})
             .has_value());
}

void check_watch_record_and_keepawake() {
  const auto on_input = parse(
      {"--backend", "switch", "--capture", "0", "--record-on-input",
       "--keepawake", "0", "--keepawake-key", "RStickNudge", "--watch-port",
       "47901", "--watch-token", "abc-123", "--stream-fps", "15",
       "--stream-width", "640", "--checkpoint", "cp-01", "--run-folder",
       "/tmp/run"});
  CHECK(on_input.has_value());
  if (on_input) {
    CHECK(on_input->server.record == RecordMode::kOnInput);
    CHECK(on_input->server.record_max_bytes == 500LL * 1024 * 1024);
    CHECK(on_input->server.keepawake.idle_ms == 0);
    CHECK(on_input->server.keepawake.key == kRightStickKey);
    CHECK(on_input->server.watch.has_value());
    if (on_input->server.watch) {
      CHECK(on_input->server.watch->port == 47901);
      CHECK(on_input->server.watch->token == "abc-123");
    }
    CHECK(on_input->server.stream.fps == 15);
    CHECK(on_input->server.stream.width == 640);
    CHECK(on_input->server.checkpoint == "cp-01");
    CHECK(on_input->server.run_folder == "/tmp/run");
  }

  const auto custom_cap = parse({"--backend", "mgba", "--mgba-port", "47810",
                                 "--record", "--record-max-mb", "128"});
  CHECK(custom_cap.has_value());
  if (custom_cap) {
    CHECK(custom_cap->server.record == RecordMode::kAlways);
    CHECK(custom_cap->server.record_max_bytes == 128LL * 1024 * 1024);
    CHECK(custom_cap->server.record_every_ms == 1000);
    CHECK(custom_cap->server.record_width == 640);
  }

  const auto dense = parse({"--backend", "switch", "--capture", "0",
                            "--record-every-ms", "100", "--record-width",
                            "1280"});
  CHECK(dense.has_value());
  if (dense) {
    CHECK(dense->server.record_every_ms == 100);
    CHECK(dense->server.record_width == 1280);
  }
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--record-every-ms",
                "10"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--record-width",
                "4000"})
             .has_value());
  CHECK(!parse({"--backend", "switch", "--capture", "0", "--record-width"})
             .has_value());

  const auto no_rec =
      parse({"--backend", "switch", "--capture", "0", "--no-record"});
  CHECK(no_rec.has_value() && no_rec->server.record == RecordMode::kOff);

  // A Switch daemon keeps awake by default with the right-stick nudge, never
  // B (it crouches in Scarlet/Violet); a button only when asked for.
  if (no_rec) {
    CHECK(no_rec->server.keepawake.idle_ms == 180000);
    CHECK(no_rec->server.keepawake.key == kRightStickKey);
  }
  const auto button = parse({"--backend", "switch", "--capture", "0",
                             "--keepawake-key", "B"});
  CHECK(button.has_value() && button->server.keepawake.key == "B");

  // Invalid watch, record, and keepawake values.
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--watch-token",
                "bad token"})
             .has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--stream-fps",
                "61"})
             .has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--stream-width",
                "10"})
             .has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--record-max-mb",
                "-1"})
             .has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--keepawake",
                "999999"})
             .has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--keepawake-key",
                "NotAKey"})
             .has_value());
}

void check_general_errors() {
  CHECK(!parse({}).has_value());
  CHECK(!parse({"--unknown"}).has_value());
  CHECK(!parse({"--backend", "other"}).has_value());
  CHECK(!parse({"--backend"}).has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port"}).has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "70000"}).has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "abc"}).has_value());
  CHECK(!parse({"--backend", "mgba", "--mgba-port", "47810", "--holder-pid",
                "0"})
             .has_value());
}

}  // namespace

int main() {
  check_version_and_hub();
  check_mgba();
  check_switch();
  check_view();
  check_watch_record_and_keepawake();
  check_general_errors();
  return TEST_RESULT();
}
