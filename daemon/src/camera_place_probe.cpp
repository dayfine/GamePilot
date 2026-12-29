#include "camera_place_probe.h"

#include <chrono>
#include <utility>

namespace gamepilot {

namespace {

// The place of `picture`, which must not change afterwards. It is not read if
// nothing else holds the reader by its turn.
std::future<CameraPlace> read_on(
    ReadThread& thread, const std::shared_ptr<const CameraPlaceReader>& reader,
    const cv::Mat& picture, std::int64_t seq, double t_ms) {
  return thread.run([held = std::weak_ptr(reader), picture, seq, t_ms] {
    CameraPlace place{seq, t_ms, {}};
    if (const auto still_held = held.lock()) {
      place.hits = still_held->read(picture);
    }
    return place;
  });
}

}  // namespace

CameraPlaceProbe::CameraPlaceProbe(
    std::shared_ptr<const CameraPlaceReader> reader, double min_dt_ms)
    : reader_(std::move(reader)), min_dt_ms_(min_dt_ms) {}

bool CameraPlaceProbe::is_due(double t_ms) const {
  return !last_t_ms_ || t_ms - *last_t_ms_ >= min_dt_ms_;
}

std::optional<CameraPlace> CameraPlaceProbe::exchange(const cv::Mat& picture,
                                                      std::int64_t seq,
                                                      double t_ms,
                                                      ReadThread& thread) {
  std::optional<CameraPlace> place;
  if (reading_.valid()) {
    if (reading_.wait_for(std::chrono::seconds(0)) !=
        std::future_status::ready) {
      return std::nullopt;
    }
    place = reading_.get();
  }
  if (is_due(t_ms)) {
    last_t_ms_ = t_ms;
    reading_ = read_on(thread, reader_, picture.clone(), seq, t_ms);
  }
  return place;
}

std::optional<CameraPlace> CameraPlaceProbe::read_now(const cv::Mat& picture,
                                                      double t_ms) {
  if (!is_due(t_ms)) {
    return std::nullopt;
  }
  last_t_ms_ = t_ms;
  return CameraPlace{0, t_ms, reader_->read(picture)};
}

void CameraPlaceProbe::reset() {
  last_t_ms_.reset();
  reading_ = {};
}

}  // namespace gamepilot
