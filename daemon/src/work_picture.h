// The picture a feature probe works on: the game picture in gray at a fixed
// width ("work pixels"), and the mask of where its features are kept.

#pragma once

#include <opencv2/core.hpp>
#include <vector>

#include "viewport.h"

namespace gamepilot {

// `width` by the height that keeps the picture's aspect (width over height).
cv::Size work_size_of(int width, double picture_aspect);

// CV_8U: 255 inside `box` less the `exclude` boxes, all picture-relative.
cv::Mat feature_mask(const Box& box, const std::vector<Box>& exclude,
                     cv::Size work_size);

// A BGR picture of any size in gray work pixels.
cv::Mat gray_work_picture(const cv::Mat& picture, cv::Size work_size);

}  // namespace gamepilot
