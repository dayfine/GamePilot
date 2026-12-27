// Unit tests for video capture defaults (Linux V4L2 MJPG selection) and
// --capture-check warm-up frame skipping past initial black HDMI lock-in
// frames.

#include "video_capture.h"

#include <cstddef>
#include <utility>
#include <vector>

#include "check.h"

using namespace gamepilot;

namespace {

class ManualClock : public Clock {
 public:
  double now_ms() const override { return now_; }
  void advance(double ms) { now_ += ms; }

 private:
  double now_ = 0.0;
};

class SequenceFrameSource : public FrameSource {
 public:
  SequenceFrameSource(std::vector<cv::Mat> frames, ManualClock* clock = nullptr,
                      double step_ms = 0.0)
      : frames_(std::move(frames)), clock_(clock), step_ms_(step_ms) {}

  bool read(cv::Mat& frame) override {
    if (clock_ != nullptr && step_ms_ > 0.0) {
      clock_->advance(step_ms_);
    }
    if (index_ >= frames_.size()) {
      return false;
    }
    frame = frames_[index_++].clone();
    return true;
  }

  double frame_rate() const override { return 60.0; }
  std::size_t reads() const { return index_; }

 private:
  std::vector<cv::Mat> frames_;
  ManualClock* clock_ = nullptr;
  double step_ms_ = 0.0;
  std::size_t index_ = 0;
};

cv::Mat solid_frame(unsigned char b, unsigned char g, unsigned char r) {
  return cv::Mat(16, 16, CV_8UC3, cv::Scalar(b, g, r));
}

void check_effective_capture_fourcc() {
  CHECK(effective_capture_fourcc("", /*prefer_mjpg=*/true) == "MJPG");
  CHECK(effective_capture_fourcc("", /*prefer_mjpg=*/false).empty());
  CHECK(effective_capture_fourcc("YUYV", /*prefer_mjpg=*/true) == "YUYV");
  CHECK(effective_capture_fourcc("YUYV", /*prefer_mjpg=*/false) == "YUYV");
}

void check_warmup_returns_first_lit_frame() {
  ManualClock clock;
  SequenceFrameSource source(
      {solid_frame(0, 0, 0), solid_frame(2, 2, 2), solid_frame(0, 0, 0),
       solid_frame(120, 140, 160), solid_frame(255, 255, 255)},
      &clock, 16.0);
  cv::Mat frame;
  int blacks = -1;
  CHECK(read_warmup_frame(source, clock, frame, kWarmupMaxFrames,
                          kWarmupTimeoutMs, &blacks));
  CHECK(source.reads() == 4);
  CHECK(blacks == 3);
  CHECK(frame.at<cv::Vec3b>(0, 0) == cv::Vec3b(120, 140, 160));
}

void check_warmup_immediate_lit_frame() {
  ManualClock clock;
  SequenceFrameSource source(
      {solid_frame(80, 90, 100), solid_frame(200, 200, 200)}, &clock, 16.0);
  cv::Mat frame;
  CHECK(read_warmup_frame(source, clock, frame));
  CHECK(source.reads() == 1);
  CHECK(frame.at<cv::Vec3b>(0, 0) == cv::Vec3b(80, 90, 100));
}

void check_warmup_stops_at_max_frames() {
  ManualClock clock;
  std::vector<cv::Mat> blacks(10, solid_frame(0, 0, 0));
  SequenceFrameSource source(std::move(blacks), &clock, 16.0);
  cv::Mat frame;
  CHECK(read_warmup_frame(source, clock, frame, /*max_frames=*/5,
                          /*timeout_ms=*/1000.0));
  CHECK(source.reads() == 5);
  CHECK(!frame.empty());
}

void check_warmup_stops_at_timeout() {
  ManualClock clock;
  std::vector<cv::Mat> blacks(15, solid_frame(0, 0, 0));
  SequenceFrameSource source(std::move(blacks), &clock, 400.0);
  cv::Mat frame;
  CHECK(read_warmup_frame(source, clock, frame, /*max_frames=*/15,
                          /*timeout_ms=*/1000.0));
  // 3 reads advance the clock to 1200 ms >= 1000 ms.
  CHECK(source.reads() == 3);
  CHECK(!frame.empty());
}

// Issue #1134: a card that sends 2 s of black after the stream opens (120
// frames at 60 fps) still gets its first lit frame within the default window.
void check_warmup_waits_out_seconds_of_black() {
  ManualClock clock;
  std::vector<cv::Mat> frames(120, solid_frame(0, 0, 0));
  frames.push_back(solid_frame(120, 140, 160));
  SequenceFrameSource source(std::move(frames), &clock, 1000.0 / 60);
  cv::Mat frame;
  int blacks = 0;
  CHECK(read_warmup_frame(source, clock, frame, kWarmupMaxFrames,
                          kWarmupTimeoutMs, &blacks));
  CHECK(blacks == 120);
  CHECK(frame.at<cv::Vec3b>(0, 0) == cv::Vec3b(120, 140, 160));
}

// Issue #1134: limited-range black is 16 per channel, not 0; it is skipped too.
void check_warmup_skips_limited_range_black() {
  ManualClock clock;
  SequenceFrameSource source({solid_frame(16, 16, 16), solid_frame(17, 16, 18),
                              solid_frame(80, 90, 100)},
                             &clock, 16.0);
  cv::Mat frame;
  int blacks = 0;
  CHECK(read_warmup_frame(source, clock, frame, kWarmupMaxFrames,
                          kWarmupTimeoutMs, &blacks));
  CHECK(blacks == 2);
  CHECK(frame.at<cv::Vec3b>(0, 0) == cv::Vec3b(80, 90, 100));
}

void check_warmup_keeps_last_frame_on_eof() {
  ManualClock clock;
  SequenceFrameSource source({solid_frame(0, 0, 0), solid_frame(1, 2, 3)},
                             &clock, 16.0);
  cv::Mat frame;
  CHECK(read_warmup_frame(source, clock, frame));
  CHECK(source.reads() == 2);
  CHECK(frame.at<cv::Vec3b>(0, 0) == cv::Vec3b(1, 2, 3));
}

void check_warmup_empty_source_fails() {
  ManualClock clock;
  SequenceFrameSource empty_source({}, &clock, 16.0);
  cv::Mat frame;
  CHECK(!read_warmup_frame(empty_source, clock, frame));

  SequenceFrameSource empty_mat_source({cv::Mat()}, &clock, 16.0);
  CHECK(!read_warmup_frame(empty_mat_source, clock, frame));
}

}  // namespace

int main() {
  check_effective_capture_fourcc();
  check_warmup_returns_first_lit_frame();
  check_warmup_immediate_lit_frame();
  check_warmup_stops_at_max_frames();
  check_warmup_stops_at_timeout();
  check_warmup_waits_out_seconds_of_black();
  check_warmup_skips_limited_range_black();
  check_warmup_keeps_last_frame_on_eof();
  check_warmup_empty_source_fails();
  return TEST_RESULT();
}
