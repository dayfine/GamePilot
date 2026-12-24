// Reads core.camera_place@1's pictures on a thread of its own, one after the
// other: a read takes tens of milliseconds a map, and the server's thread also
// hands timed inputs to the controller.

#pragma once

#include <condition_variable>
#include <cstdint>
#include <deque>
#include <future>
#include <memory>
#include <mutex>
#include <opencv2/core.hpp>
#include <optional>
#include <thread>

#include "camera_place.h"

namespace gamepilot {

class CameraPlaceWorker {
 public:
  CameraPlaceWorker() = default;
  // Ends the read under way and drops the rest.
  ~CameraPlaceWorker();
  CameraPlaceWorker(const CameraPlaceWorker&) = delete;
  CameraPlaceWorker& operator=(const CameraPlaceWorker&) = delete;

  // Queues a picture, which must not change afterwards. It is not read if
  // nothing else holds the reader by its turn.
  std::future<CameraPlace> read(
      const std::shared_ptr<const CameraPlaceReader>& reader, cv::Mat picture,
      std::int64_t seq, double t_ms);

 private:
  struct Job {
    std::weak_ptr<const CameraPlaceReader> reader;
    cv::Mat picture;
    CameraPlace place;  // its seq and t_ms, then its hits
    std::promise<CameraPlace> done;
  };

  void run();

  std::mutex mutex_;
  std::condition_variable changed_;
  std::deque<Job> jobs_;
  bool stopping_ = false;
  std::thread thread_;  // started by the first read
};

// One subscribed core.camera_place@1 probe: its reader, and at most one picture
// with the worker.
class CameraPlaceProbe {
 public:
  CameraPlaceProbe(std::shared_ptr<const CameraPlaceReader> reader,
                   double min_dt_ms);

  // The place of the picture given earlier, once it is read. Gives the worker
  // a copy of this one when it has none of this probe's and min_dt_ms has
  // passed since the last. Never waits for a read.
  std::optional<CameraPlace> exchange(const cv::Mat& picture, std::int64_t seq,
                                      double t_ms, CameraPlaceWorker& worker);
  // The place of this picture, read before returning; nullopt within
  // min_dt_ms of the last.
  std::optional<CameraPlace> read_now(const cv::Mat& picture, double t_ms);
  // Forgets the picture with the worker, whose place then never comes.
  void reset();

 private:
  bool is_due(double t_ms) const;

  std::shared_ptr<const CameraPlaceReader> reader_;
  double min_dt_ms_ = 0;
  std::optional<double> last_t_ms_;  // of the last picture taken
  std::future<CameraPlace> reading_;
};

}  // namespace gamepilot
