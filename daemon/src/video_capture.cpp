#include "video_capture.h"

#include <algorithm>
#include <chrono>
#include <condition_variable>
#include <mutex>
#include <thread>
#include <utility>

#include "backend.h"
#include "capture_device.h"

namespace gamepilot {

namespace {

bool open_device(cv::VideoCapture& capture, const CaptureOpenTarget& target,
                 int api_preference) {
  return target.index ? capture.open(*target.index, api_preference)
                      : capture.open(target.path, api_preference);
}

bool is_black_frame(const cv::Mat& frame) {
  if (frame.empty()) {
    return true;
  }
  const cv::Scalar mean = cv::mean(frame);
  const int channels = std::min(frame.channels(), 3);
  double sum = 0.0;
  for (int c = 0; c < channels; c++) {
    sum += mean[c];
  }
  // Black is not always 0: a card that sends limited-range video has its black
  // at 16 per channel (a sum of 48), so the limit is 20 per channel.
  constexpr double kBlackMeanSum = 60.0;
  return sum < kBlackMeanSum;
}

class CaptureCard : public FrameSource {
 public:
  explicit CaptureCard(const CaptureCardConfig& config)
      : config_(config),
        reopen_name_(
            stable_capture_name(config.device, list_capture_devices)) {
    if (!open(resolve_capture_device(config.device, list_capture_devices))) {
      throw BackendError("cannot open capture device " + config.device);
    }
    const double rate = capture_.get(cv::CAP_PROP_FPS);
    frame_rate_ = rate > 0 ? rate : config.frame_rate;
  }

  bool read(cv::Mat& frame) override { return capture_.read(frame); }
  double frame_rate() const override { return frame_rate_; }
  bool can_recover() const override { return true; }

  bool reopen() override {
    return reopen_name_ &&
           reopen_capture_device(
               *reopen_name_, list_capture_devices,
               [this](const CaptureOpenTarget& target) { return open(target); },
               [this] { capture_.release(); });
  }

 private:
  // Opens the card and requests the configured format.
  bool open(const CaptureOpenTarget& target) {
#if defined(__linux__)
    // Prefer V4L2 on Linux so CAP_PROP_FOURCC is honored; fall back to CAP_ANY
    // if V4L2 fails to open. OpenCV V4L2 defaults to uncompressed YUYV
    // 1080p@10fps on USB 2.0 HDMI capture cards (like MacroSilicon MS2109),
    // which produces black frames / 10 fps instead of MJPG 1080p@60fps; V4L2
    // ignores MJPG cleanly on devices that only support YUYV.
    const bool opened = open_device(capture_, target, cv::CAP_V4L2) ||
                        open_device(capture_, target, cv::CAP_ANY);
    constexpr bool kPreferMjpg = true;
#else
    const bool opened = open_device(
        capture_, target,
        target.avfoundation ? cv::CAP_AVFOUNDATION : cv::CAP_ANY);
    constexpr bool kPreferMjpg = false;
#endif
    if (!opened) {
      return false;
    }
    const std::string fourcc =
        effective_capture_fourcc(config_.fourcc, kPreferMjpg);
    if (fourcc.size() == 4) {
      capture_.set(cv::CAP_PROP_FOURCC,
                   cv::VideoWriter::fourcc(fourcc[0], fourcc[1], fourcc[2],
                                           fourcc[3]));
    }
    capture_.set(cv::CAP_PROP_FRAME_WIDTH, config_.width);
    capture_.set(cv::CAP_PROP_FRAME_HEIGHT, config_.height);
    capture_.set(cv::CAP_PROP_FPS, config_.frame_rate);
    return true;
  }

  CaptureCardConfig config_;
  std::optional<std::string> reopen_name_;  // nothing: never reopened
  cv::VideoCapture capture_;
  double frame_rate_ = 0;
};

class VideoReplay : public FrameSource {
 public:
  VideoReplay(const std::string& path, const Clock& clock) : clock_(clock) {
    if (!capture_.open(path, cv::CAP_ANY)) {
      throw BackendError("cannot open video " + path);
    }
    frame_rate_ = capture_.get(cv::CAP_PROP_FPS);
    if (!(frame_rate_ > 0)) {
      throw BackendError("video has no frame rate: " + path);
    }
  }

  bool read(cv::Mat& frame) override {
    if (!capture_.read(frame)) {
      return false;
    }
    const double now = clock_.now_ms();
    if (frames_ == 0) {
      start_ms_ = now;
    }
    const double due =
        start_ms_ + static_cast<double>(frames_) * 1000.0 / frame_rate_;
    frames_++;
    if (due > now) {
      std::unique_lock<std::mutex> lock(stop_mutex_);
      if (stop_cv_.wait_for(
              lock, std::chrono::duration<double, std::milli>(due - now),
              [this] { return stopped_; })) {
        return false;
      }
    }
    return true;
  }

  void stop() override {
    {
      std::lock_guard<std::mutex> lock(stop_mutex_);
      stopped_ = true;
    }
    stop_cv_.notify_all();
  }

  double frame_rate() const override { return frame_rate_; }

 private:
  const Clock& clock_;
  cv::VideoCapture capture_;
  double frame_rate_ = 0;
  double start_ms_ = 0;
  long long frames_ = 0;
  std::mutex stop_mutex_;
  std::condition_variable stop_cv_;
  bool stopped_ = false;
};

}  // namespace

std::string effective_capture_fourcc(const std::string& configured_fourcc,
                                     bool prefer_mjpg) {
  if (configured_fourcc.empty() && prefer_mjpg) {
    return "MJPG";
  }
  return configured_fourcc;
}

bool read_warmup_frame(FrameSource& source, const Clock& clock, cv::Mat& frame,
                       int max_frames, double timeout_ms, int* black_frames) {
  const double start_ms = clock.now_ms();
  bool got_frame = false;
  int blacks = 0;
  for (int i = 0; i < max_frames; i++) {
    cv::Mat candidate;
    if (!source.read(candidate) || candidate.empty()) {
      break;
    }
    frame = std::move(candidate);
    got_frame = true;
    if (!is_black_frame(frame)) {
      break;
    }
    blacks++;
    if (clock.now_ms() - start_ms >= timeout_ms) {
      break;
    }
  }
  if (black_frames != nullptr) {
    *black_frames = blacks;
  }
  return got_frame;
}

std::unique_ptr<FrameSource> open_capture_card(
    const CaptureCardConfig& config) {
  return std::make_unique<CaptureCard>(config);
}

std::unique_ptr<FrameSource> open_video_replay(const std::string& path,
                                               const Clock& clock) {
  return std::make_unique<VideoReplay>(path, clock);
}

}  // namespace gamepilot
