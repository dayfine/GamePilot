// core.camera_place@1: where the camera that took a picture stands in maps of
// 3D points, by SIFT features matched to each map's points and a camera
// without roll fitted to the matches. Numbers only: the program decides from
// the counts, the spread and the maps' agreement whether to believe a place.

#pragma once

#include <opencv2/core.hpp>
#include <opencv2/features2d.hpp>
#include <opencv2/imgproc.hpp>
#include <optional>
#include <vector>

#include "point_map_store.h"
#include "probes.h"
#include "viewport.h"

namespace gamepilot {

// A picture's features in work pixels.
struct PictureFeatures {
  std::vector<cv::Point2d> points;
  cv::Mat descriptors;  // CV_32F, one row per point
};

// Reads pictures against the maps of one probe. The same picture gives the
// same answer every time. Not thread-safe: SIFT and CLAHE keep buffers.
class CameraPlaceReader {
 public:
  // `box` is the probe's; `picture_aspect` the picture's width over height.
  CameraPlaceReader(CameraPlaceSpec spec, const Box& box, double picture_aspect,
                    std::vector<PointMap> maps);

  // The features of a BGR picture of any size.
  PictureFeatures features(const cv::Mat& picture) const;
  // The camera that took the features, in one map.
  std::optional<CameraPlaceHit> find_camera(const PointMap& map,
                                            const PictureFeatures& seen) const;
  // One hit per map, from the picture's features found once; none from the map
  // on at which an error ends the read, which is logged.
  std::vector<std::optional<CameraPlaceHit>> read(const cv::Mat& picture) const;

 private:
  CameraPlaceSpec spec_;
  cv::Size work_size_;
  cv::Mat mask_;  // CV_8U, work_size_, 255 where features are kept
  std::vector<PointMap> maps_;
  cv::Ptr<cv::SIFT> sift_;
  cv::Ptr<cv::CLAHE> clahe_;
};

}  // namespace gamepilot
