// pixel_shifts on made-up pictures: a picture moved sideways, a ground running
// under the camera with and without its plane named, and what comes into view.

#include "pixel_shifts.h"

#include <algorithm>
#include <cmath>
#include <opencv2/imgproc.hpp>
#include <vector>

#include "check.h"

using namespace gamepilot;

namespace {

const cv::Size kSize(320, 180);
constexpr double kFocal = 0.65;
constexpr double kDtMs = 200;

// Noise blurred over `softness` pixels: something to follow everywhere.
cv::Mat texture(cv::Size size, double softness) {
  cv::Mat noise(size, CV_8U);
  cv::RNG rng(7);
  rng.fill(noise, cv::RNG::UNIFORM, 0, 256);
  cv::GaussianBlur(noise, noise, cv::Size(), softness);
  cv::normalize(noise, noise, 0, 255, cv::NORM_MINMAX);
  return noise;
}

cv::Point2d at(const PixelShifts& found, int step, std::size_t i) {
  const int cols = found.cols;
  const int index = static_cast<int>(i);
  return {step / 2 + step * static_cast<double>(index % cols),
          step / 2 + step * static_cast<double>(index / cols)};
}

void check_grid() {
  const cv::Mat picture = texture(kSize, 1.5);
  PixelShiftsSpec spec;
  spec.step = 4;
  PixelShifts found = pixel_shifts(picture, picture, kDtMs, spec);
  CHECK(found.cols == 80 && found.rows == 45 && found.shifts.size() == 3600);
  spec.step = 7;
  found = pixel_shifts(picture, picture, kDtMs, spec);
  CHECK(found.cols == 46 && found.rows == 26 && found.shifts.size() == 1196);
}

// What is at x in the newest picture lay 6 to the right and 3 up before.
void check_a_moved_picture() {
  const cv::Mat scene = texture(cv::Size(360, 220), 1.5);
  const cv::Mat earlier = scene(cv::Rect(cv::Point(20, 20), kSize));
  const cv::Mat newest = scene(cv::Rect(cv::Point(26, 17), kSize));
  const PixelShiftsSpec spec;
  const PixelShifts found = pixel_shifts(newest, earlier, kDtMs, spec);
  int off = 0;
  int leaving_told = 0;
  int leaving = 0;
  for (std::size_t i = 0; i < found.shifts.size(); i++) {
    const PixelShift& shift = found.shifts[i];
    const cv::Point2d point = at(found, spec.step, i);
    if (point.x > 320 - 6 || point.y < 3) {
      leaving++;
      leaving_told += shift.miss > kNoWayBack / 4 ? 1 : 0;
    } else if (point.x > 16 && point.x < 296 && point.y > 16 && point.y < 164) {
      off += std::hypot(shift.dx - 6, shift.dy + 3) > 0.5 || shift.miss > 0.5
                 ? 1
                 : 0;
    }
  }
  CHECK(off == 0);
  CHECK(leaving > 0 && leaving_told == leaving);
}

// A level ground seen by a camera tilted 20 degrees down that runs ahead.
PassingPlane ground() {
  constexpr double kDip = 20 * CV_PI / 180;
  constexpr double kHeightsPerS = 2.4;
  return {{0, -std::cos(kDip), -std::sin(kDip)},
          cv::Vec3d(0, -std::sin(kDip), std::cos(kDip)) * kHeightsPerS};
}

// The ground's own pattern, seen `ahead` heights along the way.
cv::Mat ground_picture(const cv::Mat& pattern, double ahead) {
  constexpr double kPatternPx = 90;  // to one height
  const PassingPlane plane = ground();
  const double focal = kFocal * kSize.width;
  const cv::Vec3d forward = plane.move_per_s / cv::norm(plane.move_per_s);
  cv::Mat from(kSize, CV_32FC2);
  for (int y = 0; y < kSize.height; y++) {
    for (int x = 0; x < kSize.width; x++) {
      const cv::Vec3d ray((x - kSize.width / 2.0) / focal,
                          (y - kSize.height / 2.0) / focal, 1);
      const cv::Vec3d spot = ray / std::max(-ray.dot(plane.up), 0.05);
      from.at<cv::Vec2f>(y, x) = cv::Vec2f(
          static_cast<float>(pattern.cols / 2.0 + spot[0] * kPatternPx),
          static_cast<float>((spot.dot(forward) + ahead) * kPatternPx));
    }
  }
  cv::Mat picture;
  cv::remap(pattern, picture, from, cv::noArray(), cv::INTER_LINEAR,
            cv::BORDER_WRAP);
  return picture;
}

// Points of the picture's lower half whose shift is the ground's to a pixel.
int right_on_the_ground(const std::vector<PassingPlane>& planes) {
  const cv::Mat pattern = texture(cv::Size(1200, 1200), 5);
  const PassingPlane plane = ground();
  const cv::Vec3d move = plane.move_per_s * (kDtMs / 1000);
  PixelShiftsSpec spec;
  spec.focal = kFocal;
  spec.planes = planes;
  const cv::Mat newest = ground_picture(pattern, 3 + cv::norm(move));
  const cv::Mat earlier = ground_picture(pattern, 3);
  const cv::Mat kept = earlier.clone();
  const PixelShifts found = pixel_shifts(newest, earlier, kDtMs, spec);
  CHECK(cv::norm(earlier, kept, cv::NORM_INF) == 0);
  const cv::Point2d middle(kSize.width / 2.0, kSize.height / 2.0);
  const double focal = kFocal * kSize.width;
  int right = 0;
  for (std::size_t i = found.shifts.size() / 2; i < found.shifts.size(); i++) {
    const cv::Point2d point = at(found, spec.step, i);
    const cv::Point2d off = (point - middle) / focal;
    const cv::Vec3d ray(off.x, off.y, 1);
    const cv::Vec3d before = ray / -ray.dot(plane.up) + move;
    const cv::Point2d lay =
        middle + cv::Point2d(before[0], before[1]) * (focal / before[2]);
    const PixelShift& shift = found.shifts[i];
    const cv::Point2d told = point + cv::Point2d(shift.dx, shift.dy);
    right += cv::norm(told - lay) < 1 && shift.miss < 1 ? 1 : 0;
  }
  return right;
}

void check_the_ground() {
  const int alone = right_on_the_ground({});
  const int named = right_on_the_ground({ground()});
  std::fprintf(stderr, "ground points right: %d alone, %d with its plane\n",
               alone, named);
  CHECK(named > 1500);
  CHECK(alone < named / 2);
  // A plane that is not there takes nothing away.
  PassingPlane wrong = ground();
  wrong.move_per_s = wrong.move_per_s * -1;
  CHECK(right_on_the_ground({ground(), wrong}) >= named * 9 / 10);
}

}  // namespace

int main() {
  check_grid();
  check_a_moved_picture();
  check_the_ground();
  return TEST_RESULT();
}
