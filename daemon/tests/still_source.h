// A frame source whose picture never changes.

#pragma once

#include <chrono>
#include <opencv2/core.hpp>
#include <thread>
#include <utility>

#include "video_capture.h"

namespace gamepilot::test {

// The same picture at `fps`, as a window that does not change.
class StillSource : public FrameSource {
 public:
  StillSource(cv::Mat picture, double fps)
      : picture_(std::move(picture)), fps_(fps) {}
  bool read(cv::Mat& frame) override {
    std::this_thread::sleep_for(
        std::chrono::duration<double, std::milli>(1000 / fps_));
    frame = picture_.clone();
    return true;
  }
  double frame_rate() const override { return fps_; }

 private:
  cv::Mat picture_;
  double fps_;
};

}  // namespace gamepilot::test
