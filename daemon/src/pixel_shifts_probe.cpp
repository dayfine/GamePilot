#include "pixel_shifts_probe.h"

#include <chrono>
#include <utility>

#include "work_picture.h"

namespace gamepilot {

PixelShiftsProbe::PixelShiftsProbe(PixelShiftsProbeSpec spec,
                                   cv::Size work_size)
    : spec_(std::move(spec)), work_size_(work_size) {}

std::optional<PixelShiftsProbe::Pair> PixelShiftsProbe::take(
    const cv::Mat& picture, double t_ms) {
  // Two pictures of one moment have no speed between them.
  if (last_ && (t_ms <= last_->t_ms || t_ms - last_->t_ms < spec_.min_dt_ms)) {
    return std::nullopt;
  }
  Picture newest{gray_work_picture(picture, work_size_), t_ms};
  std::optional<Picture> earlier = std::exchange(last_, newest);
  if (!earlier) {
    return std::nullopt;
  }
  return Pair{std::move(newest), std::move(*earlier)};
}

PixelShiftsReading PixelShiftsProbe::read(const Pair& pair, std::int64_t seq,
                                          const PixelShiftsSpec& spec) {
  const double dt_ms = pair.newest.t_ms - pair.earlier.t_ms;
  return PixelShiftsReading{
      seq, pair.newest.t_ms, dt_ms,
      pixel_shifts(pair.newest.gray, pair.earlier.gray, dt_ms, spec)};
}

std::optional<PixelShiftsReading> PixelShiftsProbe::exchange(
    const cv::Mat& picture, std::int64_t seq, double t_ms, ReadThread& thread) {
  std::optional<PixelShiftsReading> done;
  if (reading_.valid()) {
    if (reading_.wait_for(std::chrono::seconds(0)) !=
        std::future_status::ready) {
      return std::nullopt;
    }
    done = reading_.get();
  }
  if (const std::optional<Pair> pair = take(picture, t_ms)) {
    reading_ = thread.run([taken = *pair, seq, shifts = spec_.shifts] {
      return read(taken, seq, shifts);
    });
  }
  return done;
}

std::optional<PixelShiftsReading> PixelShiftsProbe::read_now(
    const cv::Mat& picture, double t_ms) {
  const std::optional<Pair> pair = take(picture, t_ms);
  return pair ? std::optional(read(*pair, 0, spec_.shifts)) : std::nullopt;
}

void PixelShiftsProbe::reset() {
  last_.reset();
  reading_ = {};
}

}  // namespace gamepilot
