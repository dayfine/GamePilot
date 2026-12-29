// core.pixel_shifts@1 in the frame loop: which two pictures a reading compares,
// and which it names.

#include <chrono>
#include <cstdint>
#include <opencv2/imgproc.hpp>
#include <optional>
#include <thread>
#include <variant>

#include "check.h"
#include "probe_evaluation.h"
#include "work_picture.h"

namespace gamepilot {
namespace {

constexpr int kWidth = 640;
constexpr int kHeight = 360;
const cv::Size kWork(320, 180);

// A soft pattern moved `shift` work pixels to the right.
cv::Mat pattern(int shift) {
  cv::Mat noise(kHeight, kWidth + 200, CV_8UC3);
  cv::RNG rng(7);
  rng.fill(noise, cv::RNG::UNIFORM, 0, 256);
  cv::GaussianBlur(noise, noise, cv::Size(), 6);
  cv::normalize(noise, noise, 0, 255, cv::NORM_MINMAX);
  return noise(cv::Rect(100 - 2 * shift, 0, kWidth, kHeight)).clone();
}

FrameProbe shifts_probe(double min_dt_ms) {
  ProbeSpec spec;
  spec.id = "ground";
  spec.kind = std::string(kPixelShiftsKind);
  spec.box = Box{0, 0, 1, 1};
  spec.delivery = "latest";
  spec.pixel_shifts.min_dt_ms = min_dt_ms;
  spec.pixel_shifts.shifts.focal = 0.65625;
  return map_probe(spec, TemplateStore{}, Viewport{}, kWidth, kHeight);
}

std::optional<PixelShiftsReading> reading_of(
    const std::optional<ProbeResult>& result) {
  return result ? std::optional(std::get<PixelShiftsReading>(*result))
                : std::nullopt;
}

// The shift in the middle of the picture.
float middle_dx(const PixelShiftsReading& reading) {
  const PixelShifts& grid = reading.shifts;
  const int middle = grid.cols * (grid.rows / 2) + grid.cols / 2;
  return grid.shifts.at(static_cast<std::size_t>(middle)).dx;
}

bool near(double value, double wanted) { return std::abs(value - wanted) < .3; }

// The next result the frame loop gets, showing it `picture` as frames from
// `seq` on, 10 ms apart; `seq` is then past the frame that brought it.
std::optional<PixelShiftsReading> next_reading(FrameProbe& probe,
                                               const cv::Mat& picture,
                                               ReadThread& thread,
                                               std::int64_t& seq) {
  constexpr int kFrames = 3000;
  for (int i = 0; i < kFrames; i++) {
    const auto result = exchange_probe(probe, picture, seq,
                                       static_cast<double>(seq * 10), thread);
    seq++;
    if (result) {
      return reading_of(result);
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(2));
  }
  return std::nullopt;
}

void check_read_at_once() {
  FrameProbe probe = shifts_probe(50);
  CHECK(!evaluate_probe(probe, pattern(0), 1000));
  CHECK(!evaluate_probe(probe, pattern(9), 1000));  // the same moment
  CHECK(!evaluate_probe(probe, pattern(9), 1049));  // too soon
  const auto moved = reading_of(evaluate_probe(probe, pattern(3), 1050));
  CHECK(moved && moved->t_ms == 1050 && moved->dt_ms == 50);
  CHECK(moved && moved->shifts.cols == 80 && moved->shifts.rows == 45);
  CHECK(moved && near(middle_dx(*moved), -3));
  // It is what pixel_shifts finds in the gray work pictures.
  const PixelShifts plain = pixel_shifts(gray_work_picture(pattern(3), kWork),
                                         gray_work_picture(pattern(0), kWork),
                                         50, probe.spec.pixel_shifts.shifts);
  CHECK(moved &&
        middle_dx(*moved) == middle_dx(PixelShiftsReading{0, 0, 0, plain}));
  // Each picture is compared with the one taken before it.
  const auto back = reading_of(evaluate_probe(probe, pattern(1), 1150));
  CHECK(back && back->dt_ms == 100 && near(middle_dx(*back), 2));

  reset_probe_state(probe);
  CHECK(!evaluate_probe(probe, pattern(0), 1300));
}

void check_same_moment_without_a_least_time() {
  FrameProbe probe = shifts_probe(0);
  CHECK(!evaluate_probe(probe, pattern(0), 1000));
  CHECK(!evaluate_probe(probe, pattern(3), 1000));
  CHECK(!evaluate_probe(probe, pattern(3), 900));
  const auto moved = reading_of(evaluate_probe(probe, pattern(2), 1010));
  CHECK(moved && moved->dt_ms == 10 && near(middle_dx(*moved), -2));
}

void check_beside_the_frame_loop() {
  ReadThread thread;
  FrameProbe probe = shifts_probe(50);
  // The pictures are copied: the frame changes under the read, as a backend's
  // does.
  cv::Mat frame = pattern(0);
  CHECK(!exchange_probe(probe, frame, 1, 10, thread));
  pattern(3).copyTo(frame);
  CHECK(!exchange_probe(probe, frame, 6, 60, thread));
  frame.setTo(cv::Scalar(0, 0, 0));
  std::int64_t seq = 7;
  const auto first = next_reading(probe, frame, thread, seq);
  CHECK(first && first->seq == 6 && first->t_ms == 60 && first->dt_ms == 50);
  CHECK(first && near(middle_dx(*first), -3));

  // A reset forgets the last picture and the read with the thread; two probes
  // share the thread.
  FrameProbe twin = shifts_probe(50);
  reset_probe_state(probe);
  CHECK(!exchange_probe(probe, pattern(0), 100, 1000, thread));
  CHECK(!exchange_probe(probe, pattern(4), 110, 1100, thread));
  reset_probe_state(probe);
  CHECK(!exchange_probe(probe, pattern(0), 200, 2000, thread));
  CHECK(!exchange_probe(twin, pattern(0), 300, 3000, thread));
  std::int64_t twin_seq = 310;
  seq = 210;
  const auto after = next_reading(probe, pattern(2), thread, seq);
  const auto beside = next_reading(twin, pattern(5), thread, twin_seq);
  CHECK(after && after->seq == 210 && after->dt_ms == 100 &&
        near(middle_dx(*after), -2));
  CHECK(beside && beside->seq == 310 && near(middle_dx(*beside), -5));
}

// Whether a work picture 64 wide and `height` high is refused.
bool refuses(int height, int step) {
  ProbeSpec spec = shifts_probe(0).spec;
  spec.pixel_shifts.work_width = 64;
  spec.pixel_shifts.shifts.step = step;
  try {
    map_probe(spec, TemplateStore{}, Viewport{}, 640, 10 * height);
  } catch (const RpcError& error) {
    return error.code() == kInvalidParams;
  }
  return false;
}

void check_too_flat_a_picture() {
  CHECK(!refuses(12, 4));
  CHECK(refuses(11, 4));
  // The grid's first row is 16 pixels down.
  CHECK(!refuses(17, 32));
  CHECK(refuses(16, 32));
}

}  // namespace
}  // namespace gamepilot

int main() {
  gamepilot::check_read_at_once();
  gamepilot::check_same_moment_without_a_least_time();
  gamepilot::check_beside_the_frame_loop();
  gamepilot::check_too_flat_a_picture();
  return TEST_RESULT();
}
