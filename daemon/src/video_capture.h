// The Switch's frame source: a capture card, or a recorded video played back at
// its own frame rate. Both read through OpenCV's VideoCapture. The C++ app's
// capture (CommonFramework/VideoPipeline/Backends, Qt Multimedia) is not
// reused; its format choice is: the configured resolution if the card offers
// it, else the first of 3840x2160, 1920x1080, 2560x1440, 1280x720, at the
// highest frame rate (QFormatAggregator.cpp, build_format_set). OpenCV cannot
// list a card's formats, so here the resolution, rate and pixel format are
// requested from the config and the card's answer is read back.

#pragma once

#include <memory>
#include <optional>
#include <opencv2/core.hpp>
#include <opencv2/videoio.hpp>
#include <string>

#include "clock.h"
#include "view_source.h"

namespace gamepilot {

class FrameSource {
 public:
  virtual ~FrameSource() = default;

  // Blocks until the next frame (BGR) and writes it to `frame`. Returns false
  // when no frame came: for good, unless the source can_recover().
  virtual bool read(cv::Mat& frame) = 0;

  // Whether frames may still come after read() returned false. A capture card
  // says yes: OpenCV gives up on a read after a while with no new picture (1 s
  // on macOS) but the card keeps running. A video that ended says no.
  virtual bool can_recover() const { return false; }

  // Opens the device again, for a source that can_recover(); false when it did
  // not open. Call it on the thread that calls read(). It can block for a few
  // seconds.
  virtual bool reopen() { return false; }

  // Frames per second the source delivers.
  virtual double frame_rate() const = 0;

  // Whether what it captures can be seen, for a source that can tell (a
  // window: covered, hidden); nothing for the others.
  virtual std::optional<SourceStatus> visibility() { return std::nullopt; }

  // Wakes a blocked read() so the capture thread can exit promptly on shutdown.
  // Must be safe to call from another thread while read() is running.
  virtual void stop() {}
};

struct CaptureCardConfig {
  // A device index ("0"), an AVFoundation id ("avf:0x110000534d2109") or a
  // name or path OpenCV opens as is (capture_device.h).
  std::string device;
  int width = 1920;
  int height = 1080;
  double frame_rate = 60;
  // Four characters, e.g. "MJPG"; empty leaves the card's default (or
  // requests "MJPG" on Linux V4L2).
  std::string fourcc;
};

// Resolves the fourcc to request for a capture card. On Linux V4L2
// (`prefer_mjpg = true`), an empty fourcc defaults to "MJPG" so USB 2.0 HDMI
// capture cards (e.g. MacroSilicon MS2109) negotiate 1080p@60fps instead of
// uncompressed YUYV at 10fps; explicit fourccs are preserved unchanged.
std::string effective_capture_fourcc(const std::string& configured_fourcc,
                                     bool prefer_mjpg);

inline constexpr int kWarmupMaxFrames = 600;
inline constexpr double kWarmupTimeoutMs = 5000.0;

// Reads a frame from `source`, discarding initial all-black frames (such as
// HDMI lock-in frames on USB capture cards) up to `max_frames` or `timeout_ms`,
// whichever comes first. Keeps the last non-empty frame if every frame in the
// window is black or the source ends early. Returns false only if no non-empty
// frame could be read at all. `black_frames`, if given, gets how many black
// frames were read. Some USB cards send black for seconds after the stream
// opens in MJPG (issue #1134), so the window is 5 s, not one HDMI lock-in.
bool read_warmup_frame(FrameSource& source, const Clock& clock, cv::Mat& frame,
                       int max_frames = kWarmupMaxFrames,
                       double timeout_ms = kWarmupTimeoutMs,
                       int* black_frames = nullptr);

// Opens the capture card. Throws BackendError if it does not open or its id
// is not present.
std::unique_ptr<FrameSource> open_capture_card(const CaptureCardConfig& config);

// Opens a recorded video and plays it at its own frame rate: each frame is
// returned no earlier than its time from the first read. Throws BackendError if
// the file does not open.
std::unique_ptr<FrameSource> open_video_replay(const std::string& path,
                                               const Clock& clock);

}  // namespace gamepilot
