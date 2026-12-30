// One subscribed probe whose read is too slow for the frame loop
// (core.camera_place@1, core.ocr@1): gives its pictures to the thread that
// reads them and hands their readings to the frame loop.

#pragma once

#include <chrono>
#include <cstdint>
#include <functional>
#include <future>
#include <memory>
#include <opencv2/core.hpp>
#include <optional>
#include <utility>

#include "read_thread.h"

namespace gamepilot {

// How it reads a picture, and at most one picture with the thread. A Reading
// has the `seq` and `t_ms` of the frame it is of, set here.
template <typename Reading>
class SlowProbe {
 public:
  // `read` runs on the read thread as well as the caller's, one at a time.
  using Read = std::function<Reading(const cv::Mat&)>;

  SlowProbe(Read read, double min_dt_ms)
      : read_(std::make_shared<const Read>(std::move(read))),
        min_dt_ms_(min_dt_ms) {}

  // The reading of the picture given earlier, once it is read. Gives the
  // thread a copy of this one when it has none of this probe's and min_dt_ms
  // has passed since the last. Never waits for a read.
  std::optional<Reading> exchange(const cv::Mat& picture, std::int64_t seq,
                                  double t_ms, ReadThread& thread) {
    std::optional<Reading> reading;
    if (reading_.valid()) {
      if (reading_.wait_for(std::chrono::seconds(0)) !=
          std::future_status::ready) {
        return std::nullopt;
      }
      reading = reading_.get();
    }
    if (is_due(t_ms)) {
      last_t_ms_ = t_ms;
      reading_ = read_on(thread, picture.clone(), seq, t_ms);
    }
    return reading;
  }

  // The reading of this picture, read before returning; nullopt within
  // min_dt_ms of the last.
  std::optional<Reading> read_now(const cv::Mat& picture, double t_ms) {
    if (!is_due(t_ms)) {
      return std::nullopt;
    }
    last_t_ms_ = t_ms;
    return stamped((*read_)(picture), 0, t_ms);
  }

  // Forgets the picture with the thread, whose reading then never comes.
  void reset() {
    last_t_ms_.reset();
    reading_ = {};
  }

 private:
  static Reading stamped(Reading reading, std::int64_t seq, double t_ms) {
    reading.seq = seq;
    reading.t_ms = t_ms;
    return reading;
  }

  bool is_due(double t_ms) const {
    return !last_t_ms_ || t_ms - *last_t_ms_ >= min_dt_ms_;
  }

  // The reading of `picture`, which must not change afterwards. It is not
  // read if the probe is gone by its turn.
  std::future<Reading> read_on(ReadThread& thread, const cv::Mat& picture,
                               std::int64_t seq, double t_ms) const {
    return thread.run([held = std::weak_ptr(read_), picture, seq, t_ms] {
      const auto read = held.lock();
      return stamped(read ? (*read)(picture) : Reading{}, seq, t_ms);
    });
  }

  std::shared_ptr<const Read> read_;
  double min_dt_ms_ = 0;
  std::optional<double> last_t_ms_;  // of the last picture taken
  std::future<Reading> reading_;
};

}  // namespace gamepilot
