#include "mask_patches.h"

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace gamepilot {

namespace {

constexpr int kSet = 255;
constexpr int kAtOnce = sizeof(std::uint64_t);

// While runs are joined, a run's `patch` is the index of an earlier run of the
// same patch, or its own when it is the patch's first.
int first_run(std::vector<PixelRun>& runs, int run) {
  while (runs[static_cast<std::size_t>(run)].patch != run) {
    int& earlier = runs[static_cast<std::size_t>(run)].patch;
    earlier = runs[static_cast<std::size_t>(earlier)].patch;
    run = earlier;
  }
  return run;
}

void join(std::vector<PixelRun>& runs, int a, int b) {
  const int first_a = first_run(runs, a);
  const int first_b = first_run(runs, b);
  runs[static_cast<std::size_t>(std::max(first_a, first_b))].patch =
      std::min(first_a, first_b);
}

// The first set pixel of the row at or after `x`, or `width`.
int next_set(const std::uint8_t* row, int x, int width) {
  std::uint64_t pixels = 0;
  while (x + kAtOnce <= width) {
    std::memcpy(&pixels, row + x, sizeof pixels);
    if (pixels != 0) {
      break;
    }
    x += kAtOnce;
  }
  while (x < width && row[x] == 0) {
    x++;
  }
  return x;
}

int next_clear(const std::uint8_t* row, int x, int width) {
  while (x < width && row[x] != 0) {
    x++;
  }
  return x;
}

}  // namespace

MaskPatches patches_of(const cv::Mat& mask) {
  MaskPatches found;
  std::vector<PixelRun>& runs = found.runs;
  std::size_t row_above = 0;  // its first run
  for (int y = 0; y < mask.rows; y++) {
    const auto* row = mask.ptr<std::uint8_t>(y);
    const std::size_t this_row = runs.size();
    std::size_t above = row_above;
    int x = next_set(row, 0, mask.cols);
    while (x < mask.cols) {
      const int to = next_clear(row, x, mask.cols);
      const int own = static_cast<int>(runs.size());
      runs.push_back(PixelRun{y, x, to, own});
      while (above < this_row && runs[above].to <= x) {
        above++;
      }
      for (std::size_t k = above; k < this_row && runs[k].from < to; k++) {
        join(runs, static_cast<int>(k), own);
      }
      x = next_set(row, to, mask.cols);
    }
    row_above = this_row;
  }
  // An earlier run already holds its patch's index when a later one asks.
  for (std::size_t i = 0; i < runs.size(); i++) {
    PixelRun& run = runs[i];
    const cv::Rect pixels(run.from, run.row, run.to - run.from, 1);
    if (run.patch == static_cast<int>(i)) {
      run.patch = static_cast<int>(found.patches.size());
      found.patches.push_back(MaskPatch{pixels, pixels.width});
      continue;
    }
    run.patch = runs[static_cast<std::size_t>(run.patch)].patch;
    MaskPatch& patch = found.patches[static_cast<std::size_t>(run.patch)];
    patch.box |= pixels;
    patch.area += pixels.width;
  }
  return found;
}

cv::Mat patch_mask(const MaskPatches& found, int patch) {
  const cv::Rect& box = found.patches[static_cast<std::size_t>(patch)].box;
  cv::Mat own = cv::Mat::zeros(box.size(), CV_8UC1);
  for (const PixelRun& run : found.runs) {
    if (run.patch == patch) {
      own.row(run.row - box.y)
          .colRange(run.from - box.x, run.to - box.x)
          .setTo(kSet);
    }
  }
  return own;
}

}  // namespace gamepilot
