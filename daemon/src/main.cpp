// gamepilot_daemon: serves the v1 wire protocol (protocol/v1) over one backend
// (mgba, switch, or view) or runs the standalone watch hub (--hub).
//
// Handles live/lockstep frame capture, input scheduling, optional frame
// recording, keep-awake presses, and the HTTP watch page / hub registry.
// Run `gamepilot_daemon --help` for the full CLI reference and backend modes;
// see docs/switch-bring-up.md for console bring-up and protocol/v1/README.md
// for the wire protocol.

#include <atomic>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <exception>
#include <memory>
#include <optional>
#include <stdexcept>
#include <string>

#include "board_session.h"
#include "capture_device.h"
#include "cli_flags.h"
#include "fake_switch.h"
#include "holder_watch.h"
#include "mgba_backend.h"
#include "net.h"
#include "server.h"
#include "stop_grace.h"
#include "switch_backend.h"
#include "switch_geometry.h"
#include "view_backend.h"
#include "watch_hub.h"
#include "window_capture.h"

#ifndef _WIN32
#include <unistd.h>
#endif

#ifndef GAMEPILOT_VERSION
#define GAMEPILOT_VERSION "dev"
#endif

namespace {

std::atomic<bool> g_stop{false};

extern "C" void on_signal(int) { g_stop.store(true); }

// A signal the daemon did not finish on within the grace (stop_grace.h): it
// exits now, its buttons as the board last had them.
[[noreturn]] void exit_unstopped() {
  std::fprintf(stderr,
               "daemon: still running %.0f s after the stop signal (a call "
               "that never returns: the board not answering?); exiting now\n",
               gamepilot::kStopGraceMs / 1000);
  std::fflush(stderr);
  std::_Exit(1);
}

int usage() {
  std::fputs(
      "usage: gamepilot_daemon --backend mgba --mgba-port N [--port 47900] "
      "[--log FILE] [--fast | --speed S]\n"
      "       gamepilot_daemon --backend switch (--replay VIDEO | --capture "
      "DEVICE) [--serial PORT] [--set-controller-mode]\n"
      "         [--viewport nso-gba|native|x,y,w,h] [--port 47900] "
      "[--log FILE | --session-log FILE]\n"
      "       gamepilot_daemon --backend switch [--serial PORT] --board-check "
      "[--set-controller-mode]\n"
      "       gamepilot_daemon --backend switch (--capture DEVICE | --replay "
      "VIDEO) --capture-check PNG\n"
      "       either --capture with [--capture-fourcc MJPG|YUYV|...] "
      "(default: the card's; MJPG on Linux)\n"
      "       either with [--watch-port 47901] [--listen 127.0.0.1] "
      "[--watch-token T]\n"
      "         [--registry DIR] [--checkpoint ID] [--run-folder DIR] "
      "[--stream-fps 30]\n"
      "         [--stream-width 1280] for the watch page\n"
      "       either with [--record | --record-on-input | --no-record] "
      "[--record-max-mb N]\n"
      "         [--record-every-ms 1000] [--record-width 640]\n"
      "         [--keepawake SECONDS] [--keepawake-key KEY]\n"
      "         [--ocr-model DIR] (rec.onnx and dict.txt, for core.ocr@1)\n"
      "       gamepilot_daemon --backend view (--window-pid PID | "
      "--window-app PATH | --replay VIDEO) [--window-title T]\n"
      "         [--crop x,y,w,h | --crop auto] [--stale-s 10] [--name NAME] "
      "[--source LABEL] [--tail-log FILE]\n"
      "       gamepilot_daemon --hub --registry DIR [--watch-port 47901] "
      "[--listen 127.0.0.1]\n"
      "       gamepilot_daemon --list-captures   (INDEX, --capture id, name; "
      "macOS)\n"
      "       gamepilot_daemon --version\n",
      stderr);
  return 2;
}

using gamepilot::Flags;

// How the frames are paced, for the "listening" line.
std::string pace_note(const gamepilot::ServerOptions& options) {
  if (options.fast) {
    return " (fast)";
  }
  if (options.speed == 1) {
    return "";
  }
  char note[32];
  std::snprintf(note, sizeof note, " (speed %gx)", options.speed);
  return note;
}

// Serves until a signal; returns the exit status.
int serve(gamepilot::Backend& backend, const gamepilot::ServerOptions& options,
          const gamepilot::Clock& clock) {
  gamepilot::Server server(backend, options, clock);
  // The watch line first: the runner reads both ports once it sees
  // "listening".
  if (options.watch) {
    std::fprintf(stderr, "daemon: watch page on http://%s:%u/\n",
                 options.watch->listen.c_str(),
                 static_cast<unsigned>(server.watch_port()));
    if (options.watch->listen != "127.0.0.1") {
      std::fprintf(stderr,
                   "daemon: the watch page is open to the network (--listen "
                   "%s): anyone who reaches it can watch; Stop takes the "
                   "run's token\n",
                   options.watch->listen.c_str());
    }
  }
  std::fprintf(stderr, "daemon: listening on 127.0.0.1:%u%s\n",
               static_cast<unsigned>(server.port()),
               pace_note(options).c_str());
  try {
    server.run(g_stop);
    return 0;
  } catch (const std::exception& error) {
    std::fprintf(stderr, "daemon: %s\n", error.what());
    return 1;
  }
}

int run_view(const Flags& flags) {
  const gamepilot::Clock clock;
  std::unique_ptr<gamepilot::FrameSource> source =
      flags.replay.empty() ? gamepilot::open_window_capture(flags.window)
                           : gamepilot::open_video_replay(flags.replay, clock);
  gamepilot::ViewBackend backend(std::move(source), clock, flags.view);
  std::fprintf(stderr,
               "daemon: view-only %s, %dx%d at %.2f fps; no input is taken\n",
               flags.server.source.c_str(), backend.info().width,
               backend.info().height, backend.info().frame_rate);
  return serve(backend, flags.server, clock);
}

int run_mgba(const Flags& flags) {
  const gamepilot::Clock clock;
  gamepilot::MgbaBackend backend(flags.mgba_port);
  std::fprintf(
      stderr, "daemon: mgba bridge on %u, game %s, held at frame %lld\n",
      static_cast<unsigned>(flags.mgba_port), backend.info().game_code.c_str(),
      static_cast<long long>(backend.seq()));
  const int status = serve(backend, flags.server, clock);
  std::fprintf(stderr,
               "daemon: stopped at frame %lld; %lld KEYS applied late\n",
               static_cast<long long>(backend.seq()),
               static_cast<long long>(backend.late_keys()));
  return status;
}

// Starts the board's session on --serial: prints what it said, or throws.
void start_board(gamepilot::BoardSession& session, const Flags& flags) {
  constexpr auto kFirstStatusTimeout = gamepilot::pa::Milliseconds(2000);
  constexpr auto kControllerReadyTimeout = gamepilot::pa::Milliseconds(5000);
  const gamepilot::BoardInfo info = session.start(flags.set_controller_mode);
  const gamepilot::BoardStatus status =
      flags.board_check && info.mode_changed
          ? session.wait_for_controller(kControllerReadyTimeout)
          : session.first_status(kFirstStatusTimeout);
  std::fprintf(stderr, "daemon: board %s; %s\n",
               gamepilot::describe(info).c_str(),
               gamepilot::describe(status).c_str());
}

// With no --serial, FakeSwitch's board: a dry run of the check.
int run_board_check(const Flags& flags) {
  gamepilot::BoardLog log;
  if (flags.serial.empty()) {
    const gamepilot::Clock clock;
    gamepilot::FakeSwitch board(clock);
    gamepilot::BoardSession session(board, log);
    start_board(session, flags);
    return 0;
  }
  gamepilot::SerialBoardPort port(flags.serial);
  gamepilot::BoardSession session(port, log);
  start_board(session, flags);
  return 0;
}

int run_capture_check(const Flags& flags) {
  const gamepilot::Clock clock;
  // With --replay, the video's first frame: a dry run of the check.
  const std::unique_ptr<gamepilot::FrameSource> source =
      flags.replay.empty()
          ? gamepilot::open_capture_card(
                {.device = flags.capture, .fourcc = flags.capture_fourcc})
          : gamepilot::open_video_replay(flags.replay, clock);
  const std::string& from =
      flags.replay.empty() ? flags.capture : flags.replay;
  cv::Mat frame;
  int black_frames = 0;
  if (!gamepilot::read_warmup_frame(*source, clock, frame,
                                    gamepilot::kWarmupMaxFrames,
                                    gamepilot::kWarmupTimeoutMs,
                                    &black_frames)) {
    std::fprintf(stderr, "daemon: no frame from %s\n", from.c_str());
    return 1;
  }
  int rereads = 0;
  const gamepilot::GeometryCheck check = gamepilot::check_live_geometry(
      *source, frame, flags.switch_options.viewport.picture,
      gamepilot::kGeometryRereads, &rereads);
  gamepilot::save_png(flags.capture_check, frame);
  if (rereads > 0) {
    std::fprintf(stderr,
                 "daemon: the picture did not fit at first; read %d more\n",
                 rereads);
  }
  std::fprintf(stderr,
               "daemon: %dx%d at %.2f fps after %d black frames, saved %s; "
               "%s\n",
               frame.cols, frame.rows, source->frame_rate(), black_frames,
               flags.capture_check.c_str(), gamepilot::describe(check).c_str());
  return check.ok ? 0 : 1;
}

// Inputs go to `session` (the board, or the fake one).
int serve_switch(const Flags& flags, const gamepilot::Clock& clock,
                 gamepilot::BoardSession& session, const char* inputs) {
  std::unique_ptr<gamepilot::FrameSource> source =
      flags.replay.empty()
          ? gamepilot::open_capture_card(
                {.device = flags.capture, .fourcc = flags.capture_fourcc})
          : gamepilot::open_video_replay(flags.replay, clock);
  gamepilot::SwitchBackend backend(std::move(source), session, clock,
                                   flags.switch_options);
  std::fprintf(stderr,
               "daemon: switch, %s %s, %dx%d at %.2f fps; inputs go to %s\n",
               flags.replay.empty() ? "capture" : "replay",
               flags.replay.empty() ? flags.capture.c_str()
                                    : flags.replay.c_str(),
               backend.info().width, backend.info().height,
               backend.info().frame_rate, inputs);
  const int status = serve(backend, flags.server, clock);
  backend.release();
  return status;
}

int run_switch(const Flags& flags) {
  const gamepilot::Clock clock;
  gamepilot::BoardLog log(/*quiet=*/flags.serial.empty());
  if (flags.serial.empty()) {
    gamepilot::FakeSwitch board(clock);
    gamepilot::BoardSession session(board, log);
    start_board(session, flags);
    return serve_switch(flags, clock, session, "a fake controller board");
  }
  gamepilot::SerialBoardPort port(flags.serial);
  gamepilot::BoardSession session(port, log);
  start_board(session, flags);
  return serve_switch(flags, clock, session, flags.serial.c_str());
}

// The hub, in a session of its own (no terminal's Ctrl-C or hangup reaches
// it); 0 when another hub has the port.
int run_hub(const Flags& flags) {
  gamepilot::HubOptions options;
  options.registry = flags.server.registry;
  // The registry is $GAMEPILOT_RUNS/.watch; the runs' results sit beside it.
  options.results = flags.server.registry + "/../RESULTS.tsv";
  options.runs = flags.server.registry + "/..";
  if (flags.server.watch) {
    options.listen = flags.server.watch->listen;
    options.port = flags.server.watch->port;
  }
#ifndef _WIN32
  setsid();
  std::signal(SIGHUP, SIG_IGN);
#endif
  std::optional<gamepilot::WatchHub> hub;
  try {
    hub.emplace(options);
  } catch (const gamepilot::AddressInUseError& error) {
    std::fprintf(stderr, "daemon: hub not started (%s): one already runs\n",
                 error.what());
    return 0;
  } catch (const std::runtime_error& error) {
    std::fprintf(stderr, "daemon: hub failed to start: %s\n", error.what());
    return 1;
  }
  std::fprintf(stderr, "daemon: hub on http://%s:%u/ for %s\n",
               options.listen.c_str(), static_cast<unsigned>(hub->port()),
               options.registry.c_str());
  hub->run(g_stop);
  return 0;
}

// --list-captures: one line per capture device (capture_device.h). Opens
// none, so it is safe while another program captures.
int list_captures() {
  try {
    std::fputs(gamepilot::format_capture_devices(
                   gamepilot::list_capture_devices())
                   .c_str(),
               stdout);
    return 0;
  } catch (const std::exception& error) {
    std::fprintf(stderr, "daemon: %s\n", error.what());
    return 1;
  }
}

}  // namespace

int main(int argc, char** argv) {
  const std::optional<gamepilot::Flags> parsed =
      gamepilot::parse_flags(argc, argv);
  if (!parsed) {
    return usage();
  }
  const gamepilot::Flags& flags = *parsed;
  if (flags.version) {
    std::printf("gamepilot_daemon %s\n", GAMEPILOT_VERSION);
    return 0;
  }
  if (flags.list_captures) {
    return list_captures();
  }

  std::signal(SIGINT, on_signal);
  std::signal(SIGTERM, on_signal);
#ifdef SIGPIPE
  std::signal(SIGPIPE, SIG_IGN);
#endif
  const gamepilot::StopGrace grace(g_stop, gamepilot::kStopGraceMs,
                                   exit_unstopped);
  std::optional<gamepilot::HolderWatch> holder;
  if (flags.holder_pid != 0) {
    holder.emplace(g_stop, flags.holder_pid, gamepilot::kHolderPollMs);
  }

  try {
    gamepilot::init_sockets();
    if (flags.hub) {
      return run_hub(flags);
    }
    if (flags.backend == "mgba") {
      return run_mgba(flags);
    }
    if (flags.backend == "view") {
      return run_view(flags);
    }
    if (flags.board_check) {
      return run_board_check(flags);
    }
    if (!flags.capture_check.empty()) {
      return run_capture_check(flags);
    }
    return run_switch(flags);
  } catch (const std::exception& error) {
    std::fprintf(stderr, "daemon: %s\n", error.what());
    return 1;
  }
}
