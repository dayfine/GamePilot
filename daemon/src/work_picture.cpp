#include "work_picture.h"

#include <algorithm>
#include <cmath>
#include <opencv2/imgproc.hpp>

namespace gamepilot {

namespace {

cv::Rect work_rect(const Box& box, cv::Size size) {
  const cv::Rect rect(static_cast<int>(std::lround(box.x * size.width)),
                      static_cast<int>(std::lround(box.y * size.height)),
                      static_cast<int>(std::lround(box.w * size.width)),
                      static_cast<int>(std::lround(box.h * size.height)));
  return rect & cv::Rect(0, 0, size.width, size.height);
}

}  // namespace

cv::Size work_size_of(int width, double picture_aspect) {
  return {width,
          std::max(1, static_cast<int>(std::lround(width / picture_aspect)))};
}

cv::Mat feature_mask(const Box& box, const std::vector<Box>& exclude,
                     cv::Size work_size) {
  constexpr int kKept = 255;
  cv::Mat mask = cv::Mat::zeros(work_size, CV_8U);
  mask(work_rect(box, work_size)).setTo(kKept);
  for (const Box& hole : exclude) {
    mask(work_rect(hole, work_size)).setTo(0);
  }
  return mask;
}

cv::Mat gray_work_picture(const cv::Mat& picture, cv::Size work_size) {
  cv::Mat work = picture;
  if (picture.size() != work_size) {
    cv::resize(picture, work, work_size, 0, 0, cv::INTER_AREA);
  }
  cv::Mat gray;
  cv::cvtColor(work, gray, cv::COLOR_BGR2GRAY);
  return gray;
}

}  // namespace gamepilot
