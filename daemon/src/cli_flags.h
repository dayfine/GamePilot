// Command-line flags for gamepilot_daemon: backend selection, server and watch
// page options, recording, keep-awake, and standalone hub / version /
// capture-listing modes.

#pragma once

#include <cstdint>
#include <optional>
#include <string>

#include "server.h"
#include "switch_backend.h"
#include "view_backend.h"
#include "window_capture.h"

namespace gamepilot {

struct Flags {
  std::string backend;
  std::uint16_t mgba_port = 0;
  std::string replay;
  std::string capture;
  std::string capture_fourcc;  // empty: the card's default (MJPG on Linux)
  std::string serial;
  bool set_controller_mode = false;
  bool board_check = false;
  std::string capture_check;
  SwitchOptions switch_options;
  ServerOptions server;
  bool hub = false;
  bool version = false;
  bool list_captures = false;  // print the capture devices and exit
  std::int64_t holder_pid = 0;  // 0: none to watch
  std::optional<RecordMode> record;  // default: by backend
  std::optional<std::int64_t> record_max_mb;  // default: 500 for on-input
  std::optional<long> record_every_ms;  // default: ServerOptions's
  std::optional<long> record_width;     // default: ServerOptions's
  std::optional<double> keepawake_s;  // default: by backend
  WindowCaptureConfig window;
  ViewOptions view;
};

// Parses and validates daemon CLI arguments, filling backend-dependent
// defaults. Returns std::nullopt if any flag is unknown, malformed, or
// incompatible with the selected mode.
std::optional<Flags> parse_flags(int argc, const char* const* argv);

}  // namespace gamepilot
