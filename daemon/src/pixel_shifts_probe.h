// One subscribed core.pixel_shifts@1 probe: keeps the last picture it read and
// has the thread find how far each part of the next one moved since.

#pragma once

#include <cstdint>
#include <future>
#include <opencv2/core.hpp>
#include <optional>

#include "probes.h"
#include "read_thread.h"

namespace gamepilot {

// Its last picture in gray work pixels, and at most one read with the thread.
class PixelShiftsProbe {
 public:
  PixelShiftsProbe(PixelShiftsProbeSpec spec, cv::Size work_size);

  // The reading of the picture given earlier, once it is done. Takes this BGR
  // picture when no read is with the thread, it is later than the last one
  // taken and min_dt_ms has passed since; the first taken gives no reading.
  // Never waits for a read.
  std::optional<PixelShiftsReading> exchange(const cv::Mat& picture,
                                             std::int64_t seq, double t_ms,
                                             ReadThread& thread);
  // This picture's reading, done before returning; nullopt for the first
  // picture, for one no later than the last, and within min_dt_ms of it.
  std::optional<PixelShiftsReading> read_now(const cv::Mat& picture,
                                             double t_ms);
  // Forgets the last picture and the read with the thread.
  void reset();

 private:
  struct Picture {
    cv::Mat gray;  // never written to again: the thread may still read it
    double t_ms = 0;
  };
  struct Pair {
    Picture newest;
    Picture earlier;
  };

  static PixelShiftsReading read(const Pair& pair, std::int64_t seq,
                                 const PixelShiftsSpec& spec);
  // Makes `picture` the last one, and gives it with the one before; nullopt
  // when it is not due or is the first.
  std::optional<Pair> take(const cv::Mat& picture, double t_ms);

  PixelShiftsProbeSpec spec_;
  cv::Size work_size_;
  std::optional<Picture> last_;
  std::future<PixelShiftsReading> reading_;
};

}  // namespace gamepilot
