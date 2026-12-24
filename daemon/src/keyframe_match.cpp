#include "keyframe_match.h"

#include <algorithm>
#include <cmath>
#include <numbers>
#include <opencv2/calib3d.hpp>

#include "work_picture.h"

namespace gamepilot {

namespace {

KeyframeFeatures features_of(const cv::Mat& bgr, const KeyframeState& state) {
  const cv::Mat gray = gray_work_picture(bgr, state.work_size);
  KeyframeFeatures found;
  state.sift->detectAndCompute(gray, state.mask, found.points,
                               found.descriptors);
  return found;
}

// The frame's features fitted to one reference's, as km.py's match().
KeyframeHit fit(const KeyframeFeatures& frame, const KeyframeFeatures& ref,
                const KeyframeSpec& spec, cv::Size work) {
  constexpr std::size_t kMinPoints = 3;
  constexpr std::size_t kMinMatches = 4;
  KeyframeHit hit;
  if (frame.descriptors.empty() || ref.descriptors.empty() ||
      frame.points.size() < kMinPoints || ref.points.size() < kMinPoints) {
    return hit;
  }
  cv::BFMatcher matcher(cv::NORM_L2);
  std::vector<std::vector<cv::DMatch>> pairs;
  matcher.knnMatch(frame.descriptors, ref.descriptors, pairs, 2);
  std::vector<cv::Point2f> from;
  std::vector<cv::Point2f> to;
  for (const auto& pair : pairs) {
    if (pair.size() == 2 && pair[0].distance < spec.ratio * pair[1].distance) {
      from.push_back(
          frame.points[static_cast<std::size_t>(pair[0].queryIdx)].pt);
      to.push_back(ref.points[static_cast<std::size_t>(pair[0].trainIdx)].pt);
    }
  }
  if (from.size() < kMinMatches) {
    return hit;
  }
  std::vector<unsigned char> inliers;
  const cv::Mat affine = cv::estimateAffinePartial2D(
      from, to, inliers, cv::RANSAC, spec.ransac_px);
  if (affine.empty()) {
    return hit;
  }
  const double a = affine.at<double>(0, 0);
  const double b = affine.at<double>(1, 0);
  const double cx = work.width / 2.0;
  const double cy = work.height / 2.0;
  const double mapped_x =
      a * cx + affine.at<double>(0, 1) * cy + affine.at<double>(0, 2);
  const double mapped_y =
      b * cx + affine.at<double>(1, 1) * cy + affine.at<double>(1, 2);
  hit.inliers = cv::countNonZero(inliers);
  hit.scale = std::hypot(a, b);
  hit.rot = std::atan2(b, a) * 180.0 / std::numbers::pi;
  hit.dx = (mapped_x - cx) / work.width;
  hit.dy = (mapped_y - cy) / work.height;
  return hit;
}

}  // namespace

KeyframeState make_keyframe_state(const KeyframeSpec& spec, const Box& box,
                                  double picture_aspect,
                                  const std::vector<cv::Mat>& references) {
  KeyframeState state;
  state.work_size = work_size_of(spec.work_width, picture_aspect);
  state.mask = feature_mask(box, spec.exclude, state.work_size);
  state.sift = cv::SIFT::create(spec.features);
  for (const cv::Mat& reference : references) {
    state.references.push_back(features_of(reference, state));
  }
  return state;
}

std::optional<KeyframeMatch> keyframe_match(const cv::Mat& bgr,
                                            const cv::Rect& picture,
                                            const KeyframeSpec& spec,
                                            KeyframeState& state, double t_ms) {
  if (state.prev_t_ms && t_ms - *state.prev_t_ms < spec.min_dt_ms) {
    return std::nullopt;
  }
  state.prev_t_ms = t_ms;
  const KeyframeFeatures frame = features_of(bgr(picture), state);
  KeyframeMatch match;
  for (const KeyframeFeatures& reference : state.references) {
    match.hits.push_back(fit(frame, reference, spec, state.work_size));
  }
  return match;
}

}  // namespace gamepilot
