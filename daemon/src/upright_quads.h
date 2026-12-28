// core.upright_quads@1: four-sided figures with upright sides (walls, signs,
// doors) near a line in the picture. A figure is a connected region of pixels
// at least as pale as some level, where paleness is a pixel's darkest channel:
// every level the caller asks for is tried, so a figure is found at the level
// where it parts from what is behind it. GamePilot's own. The caller gives the
// limits and judges every number; the search itself only leaves out figures too
// narrow or too near its sides to fit.
//
// It runs in the frame loop, so its cost is the caller's to keep down: 18
// levels of a band of 350 rows at scale 2/3 take about 10 ms on a 1920x1080
// picture; every level of the whole picture at scale 1, with no limit on height
// and fit, about 0.3 s, and up to 0.5 s on some pictures.

#pragma once

#include <opencv2/core.hpp>
#include <vector>

#include "probes.h"

namespace gamepilot {

// Lengths are in game pixels.
struct UprightQuadsSpec {
  // Points of the line, x ascending: straight between them, level beyond.
  std::vector<cv::Point2d> line;
  double above = 0;       // how far above the line is searched
  double below = 0;       // and how far below it
  int first_level = 1;    // the lowest paleness level, 1..255
  int level_step = 1;     // from one level to the next
  double min_height = 1;  // of a region
  double min_fit = 0;     // least UprightQuad::fit
  double scale = 1;       // the searched picture's size, a share in (0, 1]
  // Non-empty: report each quad's `over`.
  std::vector<ColorRange> over;
  bool over_hsv = false;  // read `over` as OpenCV's 8-bit HSV, not r, g, b
};

// The quads of `picture`, a BGR game picture of any size whose size in game
// pixels is `game`, searched inside `box` (game pixels). At the searched size
// (`scale`) a region must be at least 5 columns wide, stay out of the 2 columns
// at each side of the box and end above the search's bottom in every column.
// The search's top is only checked under the quad's middle: where the line
// jumps, it may cut other columns of the figure.
UprightQuads upright_quads(const cv::Mat& picture, cv::Size game,
                           const cv::Rect& box, const UprightQuadsSpec& spec);

}  // namespace gamepilot
