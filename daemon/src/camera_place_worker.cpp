#include "camera_place_worker.h"

#include <chrono>
#include <utility>

namespace gamepilot {

CameraPlaceWorker::~CameraPlaceWorker() {
  {
    const std::lock_guard lock(mutex_);
    stopping_ = true;
  }
  changed_.notify_all();
  if (thread_.joinable()) {
    thread_.join();
  }
}

std::future<CameraPlace> CameraPlaceWorker::read(
    const std::shared_ptr<const CameraPlaceReader>& reader, cv::Mat picture,
    std::int64_t seq, double t_ms) {
  Job job{reader, std::move(picture), CameraPlace{seq, t_ms, {}}, {}};
  std::future<CameraPlace> place = job.done.get_future();
  {
    const std::lock_guard lock(mutex_);
    jobs_.push_back(std::move(job));
    if (!thread_.joinable()) {
      thread_ = std::thread([this] { run(); });
    }
  }
  changed_.notify_all();
  return place;
}

void CameraPlaceWorker::run() {
  while (true) {
    std::unique_lock lock(mutex_);
    changed_.wait(lock, [this] { return stopping_ || !jobs_.empty(); });
    if (stopping_) {
      return;
    }
    Job job = std::move(jobs_.front());
    jobs_.pop_front();
    lock.unlock();
    if (const auto reader = job.reader.lock()) {
      job.place.hits = reader->read(job.picture);
      job.done.set_value(std::move(job.place));
    }
  }
}

CameraPlaceProbe::CameraPlaceProbe(
    std::shared_ptr<const CameraPlaceReader> reader, double min_dt_ms)
    : reader_(std::move(reader)), min_dt_ms_(min_dt_ms) {}

bool CameraPlaceProbe::is_due(double t_ms) const {
  return !last_t_ms_ || t_ms - *last_t_ms_ >= min_dt_ms_;
}

std::optional<CameraPlace> CameraPlaceProbe::exchange(
    const cv::Mat& picture, std::int64_t seq, double t_ms,
    CameraPlaceWorker& worker) {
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
    reading_ = worker.read(reader_, picture.clone(), seq, t_ms);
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
