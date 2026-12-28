// core.upright_quads@1 on drawn pictures: where a wall's corners come out, at
// which level, and which figures are refused.

#include "upright_quads.h"

#include <cmath>
#include <limits>
#include <opencv2/imgproc.hpp>
#include <vector>

#include "check.h"

using namespace gamepilot;

namespace {

constexpr int kWidth = 640;
constexpr int kHeight = 360;
const cv::Size kGame(kWidth, kHeight);
const cv::Rect kWhole(cv::Point(0, 0), kGame);
const cv::Scalar kGrass(40, 160, 40);  // BGR; its darkest channel is 40
const cv::Scalar kWall(200, 190, 180);

bool near(double a, double b, double tolerance) {
  return std::abs(a - b) <= tolerance;
}

// The ground line at y = 200, searched from 150 above it to 40 below.
UprightQuadsSpec wall_spec() {
  UprightQuadsSpec spec;
  spec.line = {{0, 200}};
  spec.above = 150;
  spec.below = 40;
  spec.first_level = 60;
  spec.level_step = 20;
  spec.min_height = 30;
  spec.min_fit = 0.75;
  return spec;
}

cv::Mat meadow() { return cv::Mat(kGame, CV_8UC3, kGrass); }

void draw(cv::Mat& picture, const std::vector<cv::Point>& corners,
          const cv::Scalar& color) {
  cv::fillPoly(picture, std::vector<std::vector<cv::Point>>{corners}, color);
}

// A wall whose top falls and whose foot rises to the right, as one seen from
// its left end.
cv::Mat meadow_with_wall() {
  cv::Mat picture = meadow();
  draw(picture, {{200, 100}, {299, 120}, {299, 190}, {200, 210}}, kWall);
  return picture;
}

std::vector<UprightQuad> quads(const cv::Mat& picture,
                               const UprightQuadsSpec& spec) {
  return upright_quads(picture, kGame, kWhole, spec).quads;
}

void check_corners() {
  UprightQuadsSpec spec = wall_spec();
  for (const double scale : {1.0, 0.5}) {
    spec.scale = scale;
    const std::vector<UprightQuad> found = quads(meadow_with_wall(), spec);
    CHECK(!found.empty());  // more than one where the scaled edges blend
    if (found.empty()) {
      continue;
    }
    const UprightQuad& wall = found[0];
    const double tolerance = 2 / scale;
    CHECK(near(wall.left, 200, tolerance) && near(wall.right, 300, tolerance));
    CHECK(near(wall.top[0], 100, tolerance) &&
          near(wall.top[1], 120, tolerance));
    CHECK(near(wall.bottom[0], 211, tolerance) &&
          near(wall.bottom[1], 191, tolerance));
    CHECK(wall.level == 180);  // the highest level at or under 180
    CHECK(wall.fit > 0.95 && wall.fit <= 1);
    CHECK(!wall.over);
  }
}

// A picture of another size gives the same game pixels.
void check_picture_size() {
  cv::Mat large;
  cv::resize(meadow_with_wall(), large, kGame * 3, 0, 0, cv::INTER_NEAREST);
  const std::vector<UprightQuad> found = quads(large, wall_spec());
  CHECK(found.size() == 1);
  CHECK(!found.empty() && near(found[0].left, 200, 2) &&
        near(found[0].right, 300, 2) && near(found[0].top[0], 100, 2));
}

// Two walls that touch part at the level only the paler one reaches.
void check_levels() {
  cv::Mat picture = meadow();
  draw(picture, {{200, 100}, {299, 100}, {299, 200}, {200, 200}}, kWall);
  draw(picture, {{300, 100}, {399, 100}, {399, 200}, {300, 200}},
       cv::Scalar(130, 120, 110));
  const std::vector<UprightQuad> found = quads(picture, wall_spec());
  CHECK(found.size() == 2);
  if (found.size() == 2) {
    CHECK(found[0].level == 180 && near(found[0].right, 300, 2));
    CHECK(found[1].level == 100 && near(found[1].right, 400, 2));
  }
}

// A hole does not count against the fit: a window in a wall.
void check_hole() {
  cv::Mat picture = meadow_with_wall();
  draw(picture, {{230, 130}, {269, 130}, {269, 170}, {230, 170}},
       cv::Scalar(10, 10, 10));
  const std::vector<UprightQuad> found = quads(picture, wall_spec());
  CHECK(found.size() == 1 && found[0].fit > 0.95);
}

void check_refusals() {
  const UprightQuadsSpec spec = wall_spec();
  CHECK(quads(meadow(), spec).empty());

  cv::Mat triangle = meadow();
  draw(triangle, {{200, 200}, {300, 200}, {250, 100}}, kWall);
  CHECK(quads(triangle, spec).empty());

  cv::Mat low = meadow();
  draw(low, {{200, 180}, {299, 180}, {299, 200}, {200, 200}}, kWall);
  CHECK(quads(low, spec).empty());

  // Cut by the picture's side, by the band's top and by its bottom.
  cv::Mat aside = meadow();
  draw(aside, {{0, 100}, {99, 100}, {99, 200}, {0, 200}}, kWall);
  CHECK(quads(aside, spec).empty());
  cv::Mat high = meadow();
  draw(high, {{200, 20}, {299, 20}, {299, 200}, {200, 200}}, kWall);
  CHECK(quads(high, spec).empty());
  cv::Mat deep = meadow();
  draw(deep, {{200, 100}, {299, 100}, {299, 300}, {200, 300}}, kWall);
  CHECK(quads(deep, spec).empty());

  // Outside the box, and a line far under the picture.
  CHECK(
      upright_quads(meadow_with_wall(), kGame, cv::Rect(320, 0, 320, 360), spec)
          .quads.empty());
  UprightQuadsSpec below = spec;
  below.line = {{0, 2000}};
  CHECK(quads(meadow_with_wall(), below).empty());
}

cv::Mat meadow_with_box(int left, int right, int top, int bottom) {
  cv::Mat picture = meadow();
  draw(picture, {{left, top}, {right, top}, {right, bottom}, {left, bottom}},
       kWall);
  return picture;
}

// Each limit just met and just missed.
void check_limits() {
  UprightQuadsSpec spec = wall_spec();
  CHECK(quads(meadow_with_box(300, 304, 100, 199), spec).size() == 1);
  CHECK(quads(meadow_with_box(300, 303, 100, 199), spec).empty());
  CHECK(quads(meadow_with_box(2, 99, 100, 199), spec).size() == 1);
  CHECK(quads(meadow_with_box(1, 99, 100, 199), spec).empty());
  CHECK(quads(meadow_with_box(540, 637, 100, 199), spec).size() == 1);
  CHECK(quads(meadow_with_box(540, 638, 100, 199), spec).empty());

  // Searched from the picture's top, whose rows are blurred.
  spec.above = 200;
  CHECK(quads(meadow_with_box(200, 299, 5, 199), spec).size() == 1);
  CHECK(quads(meadow_with_box(200, 299, 4, 199), spec).empty());
  spec = wall_spec();

  // 38 rows are 19 at half size, less than half of 39.
  const cv::Mat low = meadow_with_box(200, 299, 160, 197);
  spec.scale = 0.5;
  spec.min_height = 38;
  CHECK(!quads(low, spec).empty());
  spec.min_height = 39;
  CHECK(quads(low, spec).empty());
}

// Numbers an int cannot hold.
void check_huge_numbers() {
  constexpr double kHuge = 1e300;
  UprightQuadsSpec spec = wall_spec();
  spec.above = kHuge;
  spec.below = kHuge;
  CHECK(quads(meadow_with_wall(), spec).size() == 1);
  spec.min_height = kHuge;
  CHECK(quads(meadow_with_wall(), spec).empty());

  spec = wall_spec();
  for (const double y : {kHuge, -kHuge}) {
    spec.line = {{0, y}};
    CHECK(quads(meadow_with_wall(), spec).empty());
    spec.line = {{0, 200}, {300, 200}, {301, y}};
    CHECK(quads(meadow_with_wall(), spec).size() == 1);
  }
  constexpr double kLargest = std::numeric_limits<double>::max();
  spec.line = {{-kLargest, -kLargest}, {kLargest, kLargest}};
  CHECK(quads(meadow_with_wall(), spec).empty());
}

// The line jumps under the wall's left end, so the band's top cuts the wall in
// those columns; it is still told by the rest.
void check_cut_beside_its_middle() {
  UprightQuadsSpec spec = wall_spec();
  spec.line = {{0, 290}, {210, 290}, {211, 200}};
  const std::vector<UprightQuad> found =
      quads(meadow_with_box(200, 299, 100, 199), spec);
  CHECK(found.size() == 1);
  CHECK(!found.empty() && near(found[0].left, 200, 2) &&
        near(found[0].top[0], 100, 2));
}

// The band follows the line: straight between its points, level beyond them.
void check_line() {
  UprightQuadsSpec spec = wall_spec();
  spec.line = {{100, 180}, {400, 220}};
  CHECK(quads(meadow_with_wall(), spec).size() == 1);
  spec.line = {{0, 200}, {150, 200}, {160, 60}};
  CHECK(quads(meadow_with_wall(), spec).empty());
}

void check_over() {
  cv::Mat picture = meadow_with_wall();
  UprightQuadsSpec spec = wall_spec();
  spec.over = {ColorRange{{0, 150, 0}, {60, 170, 60}}};
  const std::vector<UprightQuad> grass = quads(picture, spec);
  CHECK(grass.size() == 1 && grass[0].over && *grass[0].over > 0.95);

  spec.over = {ColorRange{{55, 100, 100}, {65, 255, 255}}};  // green
  spec.over_hsv = true;
  const std::vector<UprightQuad> green = quads(picture, spec);
  CHECK(green.size() == 1 && green[0].over && *green[0].over > 0.95);

  // Sky over the left half of the wall.
  picture(cv::Rect(0, 0, 250, 100)).setTo(cv::Scalar(20, 10, 10));
  const std::vector<UprightQuad> half = quads(picture, spec);
  CHECK(half.size() == 1 && half[0].over && near(*half[0].over, 0.5, 0.05));
}

}  // namespace

int main() {
  check_corners();
  check_picture_size();
  check_levels();
  check_hole();
  check_refusals();
  check_limits();
  check_huge_numbers();
  check_cut_beside_its_middle();
  check_line();
  check_over();
  return TEST_RESULT();
}
