// core.keyframe_match@1: where a frame sits relative to reference frames (key
// frames of a place), by SIFT features matched to each reference and a
// similarity (estimateAffinePartial2D, RANSAC) fitted to the matches. Numbers
// only: the program decides from the inliers and the pose whether it is there.

#pragma once

#include <opencv2/core.hpp>
#include <opencv2/features2d.hpp>
#include <optional>
#include <string>
#include <vector>

#include "viewport.h"

namespace gamepilot {

// Settings for core.keyframe_match@1.
struct KeyframeSpec {
  // probe.upload_template hashes of the references, whole game pictures.
  std::vector<std::string> references;
  // Picture-relative boxes left out of the probe's box (the player, the
  // minimap), in the frame and in every reference.
  std::vector<Box> exclude;
  // The picture and references are resized to this width (height by the
  // picture's aspect) before features are found.
  int work_width = 640;
  int features = 1500;     // SIFT's nfeatures
  double ratio = 0.75;     // Lowe's ratio test
  double ransac_px = 6.0;  // RANSAC reprojection threshold, work pixels
  double min_dt_ms = 0.0;  // frames closer than this to the last are skipped
};

// One reference's fit. dx, dy: where the frame's centre lands in the
// reference, less the reference's centre, as a share of the picture's width
// and height. scale: frame to reference (above 1: the reference is nearer).
// rot: degrees. All zero with no fit.
struct KeyframeHit {
  int inliers = 0;
  double dx = 0;
  double dy = 0;
  double scale = 0;
  double rot = 0;
};

struct KeyframeMatch {
  std::vector<KeyframeHit> hits;  // one per reference, in order
};

// Features of an image in work pixels.
struct KeyframeFeatures {
  std::vector<cv::KeyPoint> points;
  cv::Mat descriptors;
};

// A keyframe probe mapped onto frames: the work size, its mask and the
// references' features, found once.
struct KeyframeState {
  cv::Size work_size;
  cv::Mat mask;  // CV_8U, work_size, 255 where features are kept
  cv::Ptr<cv::SIFT> sift;
  std::vector<KeyframeFeatures> references;
  std::optional<double> prev_t_ms;
};

// The state for `spec` with its box: work size from the picture's aspect
// (picture_w_px / picture_h_px), the mask (box less excludes), and the
// features of each reference image (BGR, resized to the work size).
KeyframeState make_keyframe_state(const KeyframeSpec& spec, const Box& box,
                                  double picture_aspect,
                                  const std::vector<cv::Mat>& references);

// The picture (`picture`, frame pixels) of a BGR frame matched against every
// reference at `t_ms`; std::nullopt when it is within min_dt_ms of the last
// matched frame.
std::optional<KeyframeMatch> keyframe_match(const cv::Mat& bgr,
                                            const cv::Rect& picture,
                                            const KeyframeSpec& spec,
                                            KeyframeState& state, double t_ms);

}  // namespace gamepilot
