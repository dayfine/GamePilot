#include "pixel_shifts.h"

#include <algorithm>
#include <opencv2/imgproc.hpp>
#include <opencv2/video/tracking.hpp>

namespace gamepilot {

namespace {

// The shift each pixel of a picture of this size shows when all it shows is
// the plane.
cv::Mat plane_shift(const PassingPlane& plane, cv::Size size, double focal_px,
                    double seconds) {
  // Pixels nearer the horizon than this, or above it, move as if they lay this
  // many heights away.
  constexpr double kFarthest = 9;
  constexpr double kNearest = 0.05;  // depth in heights, kept off the camera
  const cv::Point2d middle(size.width / 2.0, size.height / 2.0);
  cv::Mat shift(size, CV_32FC2);
  for (int y = 0; y < size.height; y++) {
    for (int x = 0; x < size.width; x++) {
      const cv::Vec3d ray((x - middle.x) / focal_px, (y - middle.y) / focal_px,
                          1);
      const double sinks = std::max(-ray.dot(plane.up), 1 / kFarthest);
      const cv::Vec3d earlier = ray / sinks + plane.move_per_s * seconds;
      const double depth = std::max(earlier[2], kNearest);
      shift.at<cv::Vec2f>(y, x) = cv::Vec2f(
          static_cast<float>(middle.x + focal_px * earlier[0] / depth - x),
          static_cast<float>(middle.y + focal_px * earlier[1] / depth - y));
    }
  }
  return shift;
}

// Where each pixel of a picture lands when moved by its shift.
cv::Mat landings(const cv::Mat& shift) {
  cv::Mat landing(shift.size(), CV_32FC2);
  for (int y = 0; y < shift.rows; y++) {
    for (int x = 0; x < shift.cols; x++) {
      landing.at<cv::Vec2f>(y, x) =
          shift.at<cv::Vec2f>(y, x) +
          cv::Vec2f(static_cast<float>(x), static_cast<float>(y));
    }
  }
  return landing;
}

bool lies_in(cv::Size size, cv::Vec2f point) {
  return point[0] >= 0 && point[0] <= static_cast<float>(size.width - 1) &&
         point[1] >= 0 && point[1] <= static_cast<float>(size.height - 1);
}

// Reads flows of two pictures on a grid.
class GridFlow {
 public:
  GridFlow(cv::Size size, int step)
      : cols_((size.width - step / 2 + step - 1) / step),
        rows_((size.height - step / 2 + step - 1) / step),
        points_(rows_, cols_, CV_32FC2),
        flow_(cv::DISOpticalFlow::create(cv::DISOpticalFlow::PRESET_FAST)) {
    flow_->setFinestScale(0);
    for (int row = 0; row < rows_; row++) {
      for (int col = 0; col < cols_; col++) {
        points_.at<cv::Vec2f>(row, col) =
            cv::Vec2f(static_cast<float>(step / 2 + col * step),
                      static_cast<float>(step / 2 + row * step));
      }
    }
  }

  int cols() const { return cols_; }
  int rows() const { return rows_; }

  // The shifts from `newest` to `earlier`, each found on top of `guess`, the
  // shift of every pixel (empty: none).
  std::vector<PixelShift> read(const cv::Mat& newest, const cv::Mat& earlier,
                               const cv::Mat& guess) const {
    cv::Mat target;
    if (guess.empty()) {
      target = earlier;
    } else {
      cv::remap(earlier, target, landings(guess), cv::noArray(),
                cv::INTER_LINEAR);
    }
    cv::Mat there;
    cv::Mat back;
    flow_->calc(newest, target, there);
    flow_->calc(target, newest, back);

    cv::Mat shift(rows_, cols_, CV_32FC2);
    for (int row = 0; row < rows_; row++) {
      for (int col = 0; col < cols_; col++) {
        const cv::Vec2f at = points_.at<cv::Vec2f>(row, col);
        shift.at<cv::Vec2f>(row, col) = there.at<cv::Vec2f>(
            static_cast<int>(at[1]), static_cast<int>(at[0]));
      }
    }
    const cv::Mat landed = points_ + shift;
    cv::Mat way_back;
    cv::remap(back, way_back, landed, cv::noArray(), cv::INTER_LINEAR,
              cv::BORDER_REPLICATE);
    cv::Mat guessed = cv::Mat::zeros(rows_, cols_, CV_32FC2);
    if (!guess.empty()) {
      cv::remap(guess, guessed, landed, cv::noArray(), cv::INTER_LINEAR,
                cv::BORDER_REPLICATE);
    }

    std::vector<PixelShift> shifts;
    shifts.reserve(points_.total());
    for (int row = 0; row < rows_; row++) {
      for (int col = 0; col < cols_; col++) {
        const cv::Vec2f found = shift.at<cv::Vec2f>(row, col);
        const cv::Vec2f whole = found + guessed.at<cv::Vec2f>(row, col);
        const double miss =
            lies_in(newest.size(), points_.at<cv::Vec2f>(row, col) + whole)
                ? cv::norm(found + way_back.at<cv::Vec2f>(row, col))
                : kNoWayBack;
        shifts.push_back({whole[0], whole[1],
                          std::min(static_cast<float>(miss), kNoWayBack)});
      }
    }
    return shifts;
  }

 private:
  int cols_;
  int rows_;
  cv::Mat points_;  // CV_32FC2, the grid's points
  cv::Ptr<cv::DISOpticalFlow> flow_;
};

}  // namespace

PixelShifts pixel_shifts(const cv::Mat& newest, const cv::Mat& earlier,
                         double dt_ms, const PixelShiftsSpec& spec) {
  constexpr double kMsPerS = 1000;
  // The flow takes no view into a larger picture.
  const cv::Mat now = newest.isContinuous() ? newest : newest.clone();
  const cv::Mat before = earlier.isContinuous() ? earlier : earlier.clone();
  const GridFlow grid(now.size(), spec.step);
  PixelShifts best{grid.cols(), grid.rows(), grid.read(now, before, {})};
  for (const PassingPlane& plane : spec.planes) {
    const std::vector<PixelShift> round_plane = grid.read(
        now, before,
        plane_shift(plane, now.size(), spec.focal * now.cols, dt_ms / kMsPerS));
    std::transform(best.shifts.begin(), best.shifts.end(), round_plane.begin(),
                   best.shifts.begin(),
                   [](const PixelShift& a, const PixelShift& b) {
                     return b.miss < a.miss ? b : a;
                   });
  }
  return best;
}

}  // namespace gamepilot
