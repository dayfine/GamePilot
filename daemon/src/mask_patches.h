#pragma once

// The patches of touching pixels in a mask: what cv::connectedComponents
// gives for 4 neighbours, in the same order, without a label for every pixel.
// A colour's mask of a whole picture is mostly empty, so its rows' stretches of
// set pixels are few and joining them is several times faster.

#include <opencv2/core.hpp>
#include <vector>

namespace gamepilot {

// Set pixels side by side in one row: from `from` up to, not including, `to`.
struct PixelRun {
  int row = 0;
  int from = 0;
  int to = 0;
  int patch = 0;  // the index of its patch
};

struct MaskPatch {
  cv::Rect box;
  int area = 0;  // its pixels
};

struct MaskPatches {
  std::vector<MaskPatch> patches;  // by first pixel, row by row
  std::vector<PixelRun> runs;      // row by row
};

// `mask` is 8-bit, one channel; a pixel is set when it is not 0.
MaskPatches patches_of(const cv::Mat& mask);

// The patch's own pixels within its box, 255 where set.
cv::Mat patch_mask(const MaskPatches& found, int patch);

}  // namespace gamepilot
