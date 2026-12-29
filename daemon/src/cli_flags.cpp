#include "cli_flags.h"

#include <cstdlib>
#include <limits>
#include <string_view>

#include "keep_awake.h"
#include "run_history.h"
#include "viewport.h"
#include "watch_server.h"

namespace gamepilot {
namespace {

// Recording and keep-awake are on by default on the Switch only: mGBA's runs
// are short and its frames come back from save states.
constexpr double kSwitchKeepAwakeS = 180;
constexpr std::int64_t kDefaultOnInputMaxMb = 500;
constexpr std::int64_t kBytesPerMb = 1024LL * 1024LL;

enum class FlagMatch { kUnmatched, kMatched, kInvalid };

struct FlagArgs {
  int argc;
  const char* const* argv;
  int index;

  std::string_view current() const { return argv[index]; }
  bool has_value() const { return index + 1 < argc; }
  const char* take_value() { return argv[++index]; }
};

// A port; 0 asks for any free one.
bool parse_port(const char* text, std::uint16_t& port) {
  char* end = nullptr;
  const long value = std::strtol(text, &end, 10);
  if (end == text || *end != '\0' || value < 0 || value > 65535) {
    return false;
  }
  port = static_cast<std::uint16_t>(value);
  return true;
}

// A whole number in [low, high].
bool parse_in_range(const char* text, long low, long high, long& value) {
  char* end = nullptr;
  value = std::strtol(text, &end, 10);
  return end != text && *end == '\0' && value >= low && value <= high;
}

// A lockstep speed: a number from 0.25 to 16.
bool parse_speed(const char* text, double& speed) {
  constexpr double kMinSpeed = 0.25;
  constexpr double kMaxSpeed = 16;
  char* end = nullptr;
  const double value = std::strtod(text, &end);
  if (end == text || *end != '\0' || !(value >= kMinSpeed) ||
      !(value <= kMaxSpeed)) {
    return false;
  }
  speed = value;
  return true;
}

FlagMatch take_string(FlagArgs& args, std::string& out) {
  if (!args.has_value()) {
    return FlagMatch::kInvalid;
  }
  out = args.take_value();
  return FlagMatch::kMatched;
}

FlagMatch take_port(FlagArgs& args, std::uint16_t& out) {
  if (!args.has_value() || !parse_port(args.take_value(), out)) {
    return FlagMatch::kInvalid;
  }
  return FlagMatch::kMatched;
}

WatchOptions& watch_options(Flags& flags) {
  return flags.server.watch.emplace(
      flags.server.watch.value_or(WatchOptions{}));
}

void apply_backend_defaults(Flags& flags) {
  const bool console = flags.backend == "switch";
  flags.server.record =
      flags.record.value_or(console ? RecordMode::kAlways : RecordMode::kOff);
  const std::int64_t default_max_mb =
      flags.server.record == RecordMode::kOnInput ? kDefaultOnInputMaxMb : 0;
  flags.server.record_max_bytes =
      flags.record_max_mb.value_or(default_max_mb) * kBytesPerMb;
  if (flags.record_every_ms) {
    flags.server.record_every_ms = static_cast<double>(*flags.record_every_ms);
  }
  if (flags.record_width) {
    flags.server.record_width = static_cast<int>(*flags.record_width);
  }
  flags.server.keepawake.idle_ms =
      flags.keepawake_s.value_or(console ? kSwitchKeepAwakeS : 0) * 1000;
}

FlagMatch parse_backend_flag(FlagArgs& args, Flags& flags) {
  const std::string_view arg = args.current();
  if (arg == "--backend") {
    return take_string(args, flags.backend);
  }
  if (arg == "--mgba-port") {
    return take_port(args, flags.mgba_port);
  }
  if (arg == "--replay") {
    return take_string(args, flags.replay);
  }
  if (arg == "--capture") {
    return take_string(args, flags.capture);
  }
  if (arg == "--capture-fourcc") {
    return take_string(args, flags.capture_fourcc);
  }
  if (arg == "--serial") {
    return take_string(args, flags.serial);
  }
  if (arg == "--set-controller-mode") {
    flags.set_controller_mode = true;
    return FlagMatch::kMatched;
  }
  if (arg == "--board-check") {
    flags.board_check = true;
    return FlagMatch::kMatched;
  }
  if (arg == "--capture-check") {
    return take_string(args, flags.capture_check);
  }
  if (arg == "--viewport") {
    if (!args.has_value()) {
      return FlagMatch::kInvalid;
    }
    const std::optional<Viewport> viewport =
        parse_viewport(args.take_value(), flags.switch_options.viewport);
    if (!viewport) {
      return FlagMatch::kInvalid;
    }
    flags.switch_options.viewport = *viewport;
    return FlagMatch::kMatched;
  }
  return FlagMatch::kUnmatched;
}

FlagMatch parse_server_flag(FlagArgs& args, Flags& flags) {
  const std::string_view arg = args.current();
  if (arg == "--port") {
    return take_port(args, flags.server.port);
  }
  if (arg == "--session-log") {
    if (!args.has_value()) {
      return FlagMatch::kInvalid;
    }
    flags.server.log_path = args.take_value();
    flags.server.session_log = true;
    return FlagMatch::kMatched;
  }
  if (arg == "--log") {
    return take_string(args, flags.server.log_path);
  }
  if (arg == "--holder-pid") {
    long pid = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), 1, std::numeric_limits<long>::max(),
                        pid)) {
      return FlagMatch::kInvalid;
    }
    flags.holder_pid = pid;
    return FlagMatch::kMatched;
  }
  if (arg == "--hub") {
    flags.hub = true;
    return FlagMatch::kMatched;
  }
  if (arg == "--version") {
    flags.version = true;
    return FlagMatch::kMatched;
  }
  if (arg == "--list-captures") {
    flags.list_captures = true;
    return FlagMatch::kMatched;
  }
  if (arg == "--fast") {
    flags.server.fast = true;
    return FlagMatch::kMatched;
  }
  if (arg == "--speed") {
    if (!args.has_value() ||
        !parse_speed(args.take_value(), flags.server.speed)) {
      return FlagMatch::kInvalid;
    }
    return FlagMatch::kMatched;
  }
  return FlagMatch::kUnmatched;
}

FlagMatch parse_watch_flag(FlagArgs& args, Flags& flags) {
  const std::string_view arg = args.current();
  if (arg == "--watch-port") {
    return take_port(args, watch_options(flags).port);
  }
  if (arg == "--listen") {
    return take_string(args, watch_options(flags).listen);
  }
  if (arg == "--watch-token") {
    if (!args.has_value()) {
      return FlagMatch::kInvalid;
    }
    watch_options(flags).token = args.take_value();
    return valid_watch_token(watch_options(flags).token) ? FlagMatch::kMatched
                                                         : FlagMatch::kInvalid;
  }
  if (arg == "--stream-fps") {
    constexpr long kMaxStreamFps = 60;
    long fps = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), 1, kMaxStreamFps, fps)) {
      return FlagMatch::kInvalid;
    }
    flags.server.stream.fps = static_cast<double>(fps);
    return FlagMatch::kMatched;
  }
  if (arg == "--stream-width") {
    long width = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), kStreamMinWidth, kStreamMaxWidth,
                        width)) {
      return FlagMatch::kInvalid;
    }
    flags.server.stream.width = static_cast<int>(width);
    return FlagMatch::kMatched;
  }
  if (arg == "--ocr-model") {
    return take_string(args, flags.server.ocr_model);
  }
  if (arg == "--registry") {
    return take_string(args, flags.server.registry);
  }
  if (arg == "--checkpoint") {
    return take_string(args, flags.server.checkpoint);
  }
  if (arg == "--run-folder") {
    return take_string(args, flags.server.run_folder);
  }
  if (arg == "--name") {
    if (!args.has_value()) {
      return FlagMatch::kInvalid;
    }
    flags.server.name = args.take_value();
    return valid_run_name(flags.server.name) ? FlagMatch::kMatched
                                             : FlagMatch::kInvalid;
  }
  if (arg == "--source") {
    return take_string(args, flags.server.source);
  }
  if (arg == "--tail-log") {
    return take_string(args, flags.server.tail_log);
  }
  return FlagMatch::kUnmatched;
}

FlagMatch parse_record_flag(FlagArgs& args, Flags& flags) {
  const std::string_view arg = args.current();
  if (arg == "--record") {
    flags.record = RecordMode::kAlways;
    return FlagMatch::kMatched;
  }
  if (arg == "--record-on-input") {
    flags.record = RecordMode::kOnInput;
    return FlagMatch::kMatched;
  }
  if (arg == "--no-record") {
    flags.record = RecordMode::kOff;
    return FlagMatch::kMatched;
  }
  if (arg == "--record-max-mb") {
    constexpr long kMaxRecordMb = 100000;
    long mb = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), 0, kMaxRecordMb, mb)) {
      return FlagMatch::kInvalid;
    }
    flags.record_max_mb = static_cast<std::int64_t>(mb);
    return FlagMatch::kMatched;
  }
  if (arg == "--record-every-ms") {
    // From a frame at 20 a second to one a minute.
    constexpr long kMinRecordEveryMs = 50;
    constexpr long kMaxRecordEveryMs = 60000;
    long ms = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), kMinRecordEveryMs, kMaxRecordEveryMs,
                        ms)) {
      return FlagMatch::kInvalid;
    }
    flags.record_every_ms = ms;
    return FlagMatch::kMatched;
  }
  if (arg == "--record-width") {
    constexpr long kMinRecordWidth = 160;
    constexpr long kMaxRecordWidth = 1920;
    long width = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), kMinRecordWidth, kMaxRecordWidth,
                        width)) {
      return FlagMatch::kInvalid;
    }
    flags.record_width = width;
    return FlagMatch::kMatched;
  }
  if (arg == "--keepawake") {
    long seconds = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), 0, kMaxKeepAwakeS, seconds)) {
      return FlagMatch::kInvalid;
    }
    flags.keepawake_s = static_cast<double>(seconds);
    return FlagMatch::kMatched;
  }
  if (arg == "--keepawake-key") {
    if (!args.has_value()) {
      return FlagMatch::kInvalid;
    }
    flags.server.keepawake.key = args.take_value();
    return keep_awake_key(flags.server.keepawake.key) ? FlagMatch::kMatched
                                                      : FlagMatch::kInvalid;
  }
  return FlagMatch::kUnmatched;
}

FlagMatch parse_view_flag(FlagArgs& args, Flags& flags) {
  const std::string_view arg = args.current();
  if (arg == "--window-pid") {
    long pid = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), 1, std::numeric_limits<int>::max(),
                        pid)) {
      return FlagMatch::kInvalid;
    }
    flags.window.pid = pid;
    return FlagMatch::kMatched;
  }
  if (arg == "--window-app") {
    return take_string(args, flags.window.app_path);
  }
  if (arg == "--window-title") {
    return take_string(args, flags.window.title);
  }
  if (arg == "--crop") {
    if (!args.has_value()) {
      return FlagMatch::kInvalid;
    }
    const std::string_view crop = args.take_value();
    flags.view.find_crop = crop == "auto";
    if (!flags.view.find_crop) {
      flags.view.crop = parse_box(crop);
      if (!flags.view.crop) {
        return FlagMatch::kInvalid;
      }
    }
    return FlagMatch::kMatched;
  }
  if (arg == "--stale-s") {
    constexpr long kMaxStaleS = 3600;
    long seconds = 0;
    if (!args.has_value() ||
        !parse_in_range(args.take_value(), 1, kMaxStaleS, seconds)) {
      return FlagMatch::kInvalid;
    }
    flags.view.stale_after_ms = static_cast<double>(seconds) * 1000;
    return FlagMatch::kMatched;
  }
  return FlagMatch::kUnmatched;
}

bool parse_one_flag(FlagArgs& args, Flags& flags) {
  using Parser = FlagMatch (*)(FlagArgs&, Flags&);
  constexpr Parser kParsers[] = {
      parse_backend_flag, parse_server_flag, parse_watch_flag,
      parse_record_flag,  parse_view_flag,
  };
  for (const Parser parser : kParsers) {
    const FlagMatch result = parser(args, flags);
    if (result != FlagMatch::kUnmatched) {
      return result == FlagMatch::kMatched;
    }
  }
  return false;
}

bool validate_hub(const Flags& flags) {
  return flags.backend.empty() && !flags.server.registry.empty();
}

bool validate_mgba(const Flags& flags) {
  return flags.mgba_port != 0 && !flags.set_controller_mode;
}

// The view backend: one source (a window by pid or app, or a video), nothing
// that drives a console.
bool validate_view(Flags& flags) {
  const int sources = (flags.window.pid != 0 ? 1 : 0) +
                      (flags.window.app_path.empty() ? 0 : 1) +
                      (flags.replay.empty() ? 0 : 1);
  if (flags.server.source.empty()) {
    flags.server.source = flags.replay.empty() ? "window" : "video";
  }
  return sources == 1 && flags.capture.empty() && flags.serial.empty() &&
         !flags.set_controller_mode && !flags.board_check &&
         flags.capture_check.empty() && flags.server.keepawake.idle_ms == 0;
}

bool validate_switch(const Flags& flags) {
  constexpr std::size_t kFourccLength = 4;
  if (!flags.capture_fourcc.empty() &&
      (flags.capture_fourcc.size() != kFourccLength || flags.capture.empty())) {
    return false;
  }
  if (flags.board_check) {
    return flags.capture.empty() && flags.replay.empty();
  }
  if (!flags.capture_check.empty()) {
    return flags.replay.empty() != flags.capture.empty() &&
           flags.serial.empty() && !flags.set_controller_mode;
  }
  return flags.replay.empty() != flags.capture.empty();
}

bool validate_flags(int argc, Flags& flags) {
  if (flags.version || flags.list_captures) {
    return argc == 2;
  }
  if (flags.hub) {
    return validate_hub(flags);
  }
  apply_backend_defaults(flags);
  if (flags.backend == "mgba") {
    return validate_mgba(flags);
  }
  // A live backend runs at its own rate.
  if (flags.server.speed != 1) {
    return false;
  }
  if (flags.backend == "view") {
    return validate_view(flags);
  }
  if (flags.backend == "switch") {
    return validate_switch(flags);
  }
  return false;
}

}  // namespace

std::optional<Flags> parse_flags(int argc, const char* const* argv) {
  Flags flags;
  for (FlagArgs args{argc, argv, 1}; args.index < argc; args.index++) {
    if (!parse_one_flag(args, flags)) {
      return std::nullopt;
    }
  }
  if (!validate_flags(argc, flags)) {
    return std::nullopt;
  }
  return flags;
}

}  // namespace gamepilot
