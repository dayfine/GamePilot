// Whether a Switch capture shows the game picture where the viewport says: the
// frame's lit rows and columns (bright on average) fit the picture box, give or
// take the scaler's bleed, and span most of it. A wrong box (another app,
// another resolution, a frame cropped by the card) lights rows or columns
// outside it or leaves it half dark.
// Used by --capture-check on the console and by switch_geometry_test on the
// lab's captures.

#pragma once

#include <opencv2/core.hpp>
#include <string>

#include "video_capture.h"
#include "viewport.h"

namespace gamepilot {

struct GeometryCheck {
  bool ok = false;
  cv::Rect picture;  // the viewport's picture, in frame pixels
  cv::Rect lit;      // the lit rows and columns' span (empty: none)
};

// `picture` is the game picture normalized to the frame (Viewport::picture).
GeometryCheck check_geometry(const cv::Mat& frame, const Box& picture);

// How many more frames check_live_geometry() reads for one that fits.
inline constexpr int kGeometryRereads = 30;

// check_geometry() on `frame`, and while it fails on the next frames of
// `source`, up to `max_rereads` of them: a capture card now and then delivers
// one torn frame, and a wrong box is wrong in every frame. `frame` ends as the
// frame the result is about. `rereads`, if given, gets how many were read.
GeometryCheck check_live_geometry(FrameSource& source, cv::Mat& frame,
                                  const Box& picture,
                                  int max_rereads = kGeometryRereads,
                                  int* rereads = nullptr);

std::string describe(const GeometryCheck& check);

// Writes `frame` to `path` as a PNG. Throws BackendError on failure.
void save_png(const std::string& path, const cv::Mat& frame);

}  // namespace gamepilot
