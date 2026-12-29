// One subscribed core.camera_place@1 probe: gives its pictures to the thread
// that reads them and hands their places to the frame loop.

#pragma once

#include <cstdint>
#include <future>
#include <memory>
#include <opencv2/core.hpp>
#include <optional>

#include "camera_place.h"
#include "read_thread.h"

namespace gamepilot {

// Its reader, and at most one picture with the thread.
class CameraPlaceProbe {
 public:
  CameraPlaceProbe(std::shared_ptr<const CameraPlaceReader> reader,
                   double min_dt_ms);

  // The place of the picture given earlier, once it is read. Gives the thread
  // a copy of this one when it has none of this probe's and min_dt_ms has
  // passed since the last. Never waits for a read.
  std::optional<CameraPlace> exchange(const cv::Mat& picture, std::int64_t seq,
                                      double t_ms, ReadThread& thread);
  // The place of this picture, read before returning; nullopt within
  // min_dt_ms of the last.
  std::optional<CameraPlace> read_now(const cv::Mat& picture, double t_ms);
  // Forgets the picture with the thread, whose place then never comes.
  void reset();

 private:
  bool is_due(double t_ms) const;

  std::shared_ptr<const CameraPlaceReader> reader_;
  double min_dt_ms_ = 0;
  std::optional<double> last_t_ms_;  // of the last picture taken
  std::future<CameraPlace> reading_;
};

}  // namespace gamepilot
