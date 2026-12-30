// How far each part of the picture moved since an earlier picture: a dense
// optical flow (OpenCV's DIS), found there and back, read on a grid. The shift
// of ground that passes close under the camera is too large for the flow alone,
// so the caller can name planes, and the flow is found again round the shift
// each would show. The caller judges the shifts by `miss`; no limit is set
// here.

#pragma once

#include <opencv2/core.hpp>
#include <vector>

namespace gamepilot {

// A flat ground under a camera that does not turn, in the camera's axes: x
// right, y down, z ahead.
struct PassingPlane {
  cv::Vec3d up;          // the plane's normal, a unit vector towards the camera
  cv::Vec3d move_per_s;  // the camera's way, in its heights above the plane
};

struct PixelShiftsSpec {
  int step = 4;      // from one grid point to the next, in the pictures' pixels
  double focal = 1;  // focal length as a share of the picture's width
  std::vector<PassingPlane> planes;
};

// Where a point of the newest picture lay in the earlier one, less where it is.
struct PixelShift {
  float dx = 0;
  float dy = 0;
  // How far from the point the way there and back ends, at most kNoWayBack;
  // that much too when the shift leads out of the picture.
  float miss = 0;
};

inline constexpr float kNoWayBack = 99;

struct PixelShifts {
  int cols = 0;
  int rows = 0;
  std::vector<PixelShift> shifts;  // row by row; the first at (step / 2) twice
};

// `newest` and `earlier` are CV_8U pictures of one size, at least 12 pixels
// each way, taken `dt_ms` apart.
// Of the shifts found for a point, without a plane and round each, the one with
// the least miss is given.
PixelShifts pixel_shifts(const cv::Mat& newest, const cv::Mat& earlier,
                         double dt_ms, const PixelShiftsSpec& spec);

}  // namespace gamepilot
