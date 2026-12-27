// patches_of against OpenCV's own connected components: on masks drawn at
// random, thin to nearly full, and on shapes whose arms meet only further down.

#include "mask_patches.h"

#include <cstdint>
#include <opencv2/imgproc.hpp>
#include <string>
#include <vector>

#include "check.h"

using namespace gamepilot;

namespace {

cv::Mat drawn(const std::vector<std::string>& rows) {
  cv::Mat mask = cv::Mat::zeros(static_cast<int>(rows.size()),
                                static_cast<int>(rows[0].size()), CV_8UC1);
  for (int y = 0; y < mask.rows; y++) {
    for (int x = 0; x < mask.cols; x++) {
      if (rows[static_cast<std::size_t>(y)][static_cast<std::size_t>(x)] ==
          '#') {
        mask.at<std::uint8_t>(y, x) = 255;
      }
    }
  }
  return mask;
}

void check_as_opencv(const cv::Mat& mask) {
  cv::Mat labels;
  cv::Mat stats;
  cv::Mat centroids;
  const int count = cv::connectedComponentsWithStats(mask, labels, stats,
                                                     centroids, 4, CV_32S);
  const MaskPatches found = patches_of(mask);
  CHECK(static_cast<int>(found.patches.size()) == count - 1);
  if (static_cast<int>(found.patches.size()) != count - 1) {
    return;
  }
  bool same = true;
  for (int label = 1; label < count; label++) {
    const MaskPatch& patch = found.patches[static_cast<std::size_t>(label - 1)];
    const cv::Rect box(stats.at<int>(label, cv::CC_STAT_LEFT),
                       stats.at<int>(label, cv::CC_STAT_TOP),
                       stats.at<int>(label, cv::CC_STAT_WIDTH),
                       stats.at<int>(label, cv::CC_STAT_HEIGHT));
    same = same && patch.box == box &&
           patch.area == stats.at<int>(label, cv::CC_STAT_AREA);
    if (same) {
      const cv::Mat own = labels(box) == label;
      same = cv::countNonZero(own != patch_mask(found, label - 1)) == 0;
    }
  }
  CHECK(same);
}

void check_shapes() {
  check_as_opencv(drawn({"....", "...."}));
  check_as_opencv(drawn({"####", "####"}));
  // Arms that join at the bottom, one inside the other.
  check_as_opencv(
      drawn({"#.#.#.#", "#.#.#.#", "#.###.#", "#.....#", "#######"}));
  // Corners do not touch.
  check_as_opencv(drawn({"#.#", ".#.", "#.#"}));
  // A run over several of the row above, and one past the eight pixels that
  // are looked at together.
  check_as_opencv(drawn({"##.##.##..........#", ".#######..........#",
                         "...................", "########.#########."}));
}

void check_random() {
  cv::RNG random(20261227);
  for (const int share : {2, 20, 50, 60, 80, 98}) {
    for (const cv::Size size : {cv::Size(61, 40), cv::Size(64, 33),
                                cv::Size(1, 50), cv::Size(50, 1)}) {
      cv::Mat noise(size, CV_8UC1);
      random.fill(noise, cv::RNG::UNIFORM, 0, 100);
      check_as_opencv(noise < share);
    }
  }
}

// A mask that is part of a bigger picture: its rows do not follow each other.
void check_part_of_a_picture() {
  cv::Mat noise(80, 90, CV_8UC1);
  cv::RNG random(7);
  random.fill(noise, cv::RNG::UNIFORM, 0, 100);
  const cv::Mat mask = noise < 55;
  check_as_opencv(mask(cv::Rect(11, 5, 53, 60)));
}

}  // namespace

int main() {
  check_shapes();
  check_random();
  check_part_of_a_picture();
  return TEST_RESULT();
}
