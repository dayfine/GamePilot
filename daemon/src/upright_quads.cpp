#include "upright_quads.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <opencv2/imgproc.hpp>
#include <utility>

#include "blob_find.h"

namespace gamepilot {

namespace {

constexpr int kPalest = 255;
// A region in this many columns at the band's side may go on beyond it.
constexpr int kBorder = 2;
// Smoothing blurs this many rows under the band's top.
constexpr int kBlurredTop = 3;
// A region of fewer columns gives no slope.
constexpr int kMinColumns = 5;

int rounded(double value) { return static_cast<int>(std::lround(value)); }

// `value` without its fraction, kept in [low, high]: a caller's number may be
// too large for an int.
int whole_within(double value, int low, int high) {
  return static_cast<int>(std::clamp<double>(value, low, high));
}

// The line's y at every column of [left, right).
std::vector<double> line_heights(const std::vector<cv::Point2d>& line, int left,
                                 int right) {
  std::vector<double> heights;
  std::size_t next = 0;
  for (int x = left; x < right; x++) {
    while (next < line.size() && line[next].x <= x) {
      next++;
    }
    if (next == 0) {
      heights.push_back(line.front().y);
    } else if (next == line.size()) {
      heights.push_back(line.back().y);
    } else {
      const cv::Point2d& a = line[next - 1];
      const cv::Point2d& b = line[next];
      heights.push_back(std::lerp(a.y, b.y, (x - a.x) / (b.x - a.x)));
    }
  }
  return heights;
}

// The searched part of the picture at the work scale.
struct Band {
  cv::Mat pale;  // 8-bit: each pixel's darkest channel, smoothed
  // The first row searched in each column, and the row past the last.
  std::vector<int> top;
  std::vector<int> bottom;
  cv::Point origin;  // the band's corner in game pixels
};

cv::Mat darkest_channel(const cv::Mat& bgr) {
  std::array<cv::Mat, 3> channels;
  cv::split(bgr, channels.data());
  cv::Mat darkest;
  cv::min(channels[0], channels[1], darkest);
  cv::min(darkest, channels[2], darkest);
  return darkest;
}

// The part of `picture` under `area`, given in game pixels.
cv::Mat crop(const cv::Mat& picture, cv::Size game, const cv::Rect& area) {
  const double x_scale = static_cast<double>(picture.cols) / game.width;
  const double y_scale = static_cast<double>(picture.rows) / game.height;
  const cv::Point corner(rounded(area.x * x_scale), rounded(area.y * y_scale));
  const cv::Point end(rounded(area.br().x * x_scale),
                      rounded(area.br().y * y_scale));
  return picture(cv::Rect(corner, end) &
                 cv::Rect(cv::Point(0, 0), picture.size()));
}

// No band when the line lies wholly outside the box.
std::optional<Band> band_near_line(const cv::Mat& picture, cv::Size game,
                                   const cv::Rect& box,
                                   const UprightQuadsSpec& spec) {
  const std::vector<double> line = line_heights(spec.line, box.x, box.br().x);
  const auto [highest, lowest] = std::minmax_element(line.begin(), line.end());
  const int top = whole_within(*highest - spec.above, box.y, box.br().y);
  const int bottom = whole_within(*lowest + spec.below, box.y, box.br().y);
  if (bottom <= top) {
    return std::nullopt;
  }
  const cv::Mat bgr =
      crop(picture, game, cv::Rect(box.x, top, box.width, bottom - top));
  if (bgr.empty()) {
    return std::nullopt;
  }
  Band band;
  band.origin = cv::Point(box.x, top);
  const cv::Size size(std::max(1, rounded(box.width * spec.scale)),
                      std::max(1, rounded((bottom - top) * spec.scale)));
  cv::resize(darkest_channel(bgr), band.pale, size, 0, 0, cv::INTER_AREA);
  constexpr int kSmoothed = 3;
  cv::medianBlur(band.pale, band.pale, kSmoothed);
  for (int x = 0; x < size.width; x++) {
    const std::size_t column =
        std::min(line.size() - 1, static_cast<std::size_t>(x / spec.scale));
    const auto row = [&](double y) {
      return whole_within((y - top) * spec.scale, 0, size.height);
    };
    band.top.push_back(row(line[column] - spec.above));
    band.bottom.push_back(row(line[column] + spec.below));
  }
  return band;
}

// The 4-connected regions of the band's pixels at least as pale as a level,
// kept while the level goes down: pixels are only ever added.
class PaleRegions {
 public:
  struct Region {
    int area = 0;
    cv::Point first;  // the bounding box's corners, both inside
    cv::Point last;
    bool cut = false;  // it reaches the band's sides or its bottom
  };

  explicit PaleRegions(const Band& band)
      : band_(band),
        parent_(band.pale.total(), kAbsent),
        regions_(band.pale.total()) {}

  void add(int pixel) {
    const int width = band_.pale.cols;
    const cv::Point at(pixel % width, pixel / width);
    parent_[index(pixel)] = pixel;
    regions_[index(pixel)] = Region{1, at, at,
                                    at.x < kBorder || at.x >= width - kBorder ||
                                        at.y >= band_.bottom[index(at.x)] - 1};
    if (at.x > 0) {
      join(pixel, pixel - 1);
    }
    if (at.x < width - 1) {
      join(pixel, pixel + 1);
    }
    if (at.y > 0) {
      join(pixel, pixel - width);
    }
    if (at.y < band_.pale.rows - 1) {
      join(pixel, pixel + width);
    }
  }

  // The pixel that names the region `pixel` is in.
  int root(int pixel) {
    while (parent_[index(pixel)] != pixel) {
      int& up = parent_[index(pixel)];
      up = parent_[index(up)];
      pixel = up;
    }
    return pixel;
  }

  const Region& region(int root) const { return regions_[index(root)]; }

  // 255 on the region's pixels and its holes, with a border of one pixel.
  cv::Mat filled(int root) {
    const Region& found = region(root);
    const cv::Point size = found.last - found.first;
    cv::Mat mask(size.y + 3, size.x + 3, CV_8U, cv::Scalar(0));
    for (int y = found.first.y; y <= found.last.y; y++) {
      std::uint8_t* row = mask.ptr(y - found.first.y + 1);
      for (int x = found.first.x; x <= found.last.x; x++) {
        const int pixel = y * band_.pale.cols + x;
        if (parent_[index(pixel)] != kAbsent && this->root(pixel) == root) {
          row[x - found.first.x + 1] = kInside;
        }
      }
    }
    cv::floodFill(mask, cv::Point(0, 0), cv::Scalar(kOutside));
    return mask != kOutside;
  }

 private:
  static constexpr int kAbsent = -1;
  static constexpr std::uint8_t kInside = 2;
  static constexpr std::uint8_t kOutside = 1;

  static std::size_t index(int value) {
    return static_cast<std::size_t>(value);
  }

  void join(int pixel, int neighbour) {
    if (parent_[index(neighbour)] == kAbsent) {
      return;
    }
    int large = root(pixel);
    int small = root(neighbour);
    if (large == small) {
      return;
    }
    if (regions_[index(large)].area < regions_[index(small)].area) {
      std::swap(large, small);
    }
    parent_[index(small)] = large;
    Region& into = regions_[index(large)];
    const Region& from = regions_[index(small)];
    into.area += from.area;
    into.first = cv::Point(std::min(into.first.x, from.first.x),
                           std::min(into.first.y, from.first.y));
    into.last = cv::Point(std::max(into.last.x, from.last.x),
                          std::max(into.last.y, from.last.y));
    into.cut = into.cut || from.cut;
  }

  const Band& band_;
  std::vector<int> parent_;  // kAbsent for a pixel not pale enough yet
  std::vector<Region> regions_;
};

// The middle value; the mean of the middle two for an even count.
double median(std::vector<int> values) {
  const auto middle =
      values.begin() + static_cast<std::ptrdiff_t>(values.size() / 2);
  std::nth_element(values.begin(), middle, values.end());
  if (values.size() % 2 == 1) {
    return *middle;
  }
  return (*middle + *std::max_element(values.begin(), middle)) / 2.0;
}

// First and past-last nonzero of `count` bytes `stride` apart.
std::optional<cv::Range> extent(const std::uint8_t* bytes, int count,
                                std::size_t stride) {
  const auto set = [&](int i) {
    return bytes[static_cast<std::size_t>(i) * stride] != 0;
  };
  int first = 0;
  while (first < count && !set(first)) {
    first++;
  }
  if (first == count) {
    return std::nullopt;
  }
  int last = count - 1;
  while (!set(last)) {
    last--;
  }
  return cv::Range(first, last + 1);
}

// A straight edge: y at x is start + slope * x.
struct Edge {
  double start = 0;
  double slope = 0;
  double at(double x) const { return start + slope * x; }
};

// The edge through ys at ascending xs that a few stray points do not move: its
// slope joins the medians of the two halves.
Edge fit_edge(const std::vector<int>& xs, const std::vector<int>& ys) {
  const auto half = static_cast<std::ptrdiff_t>(xs.size() / 2);
  const auto rise = [half](const std::vector<int>& values) {
    return median({values.begin() + half, values.end()}) -
           median({values.begin(), values.begin() + half});
  };
  const double slope = rise(ys) / std::max(1.0, rise(xs));
  std::vector<double> starts;
  for (std::size_t i = 0; i < xs.size(); i++) {
    starts.push_back(ys[i] - slope * xs[i]);
  }
  std::nth_element(starts.begin(), starts.begin() + half, starts.end());
  return {starts[xs.size() / 2], slope};
}

// A quad in a region's own pixels.
struct Outline {
  int left = 0;
  int right = 0;
  Edge top;     // x from `left`
  Edge bottom;  // the same
};

// The upright sides are the medians of the rows' ends, the other two follow the
// columns' ends.
std::optional<Outline> fit_outline(const cv::Mat& mask) {
  std::vector<int> lefts;
  std::vector<int> rights;
  for (int y = 0; y < mask.rows; y++) {
    if (const auto row = extent(mask.ptr(y), mask.cols, 1)) {
      lefts.push_back(row->start);
      rights.push_back(row->end);
    }
  }
  Outline outline{rounded(median(lefts)), rounded(median(rights)), {}, {}};
  std::vector<int> xs;
  std::vector<int> tops;
  std::vector<int> bottoms;
  for (int x = outline.left; x < outline.right; x++) {
    if (const auto column = extent(mask.ptr() + x, mask.rows, mask.step)) {
      xs.push_back(x - outline.left);
      tops.push_back(column->start);
      bottoms.push_back(column->end);
    }
  }
  if (xs.size() < kMinColumns) {
    return std::nullopt;
  }
  outline.top = fit_edge(xs, tops);
  outline.bottom = fit_edge(xs, bottoms);
  const double width = outline.right - outline.left;
  if (outline.bottom.at(0) <= outline.top.at(0) ||
      outline.bottom.at(width) <= outline.top.at(width)) {
    return std::nullopt;
  }
  return outline;
}

// Pixels in both the mask and the outline over pixels in either.
double overlap(const cv::Mat& mask, const Outline& outline) {
  int both = 0;
  int drawn = 0;
  for (int x = outline.left; x < outline.right; x++) {
    const int top = rounded(outline.top.at(x - outline.left));
    const int bottom = rounded(outline.bottom.at(x - outline.left));
    drawn += std::max(0, bottom - top);
    for (int y = std::max(0, top); y < std::min(mask.rows, bottom); y++) {
      both += mask.at<std::uint8_t>(y, x) != 0 ? 1 : 0;
    }
  }
  return both / static_cast<double>(drawn + cv::countNonZero(mask) - both);
}

// Whether the band's top or bottom may have cut the outline, told by the column
// under its middle alone: where the line jumps under a figure, the band's top
// may cut a few of its columns and the rest still shows its shape. `corner` is
// the mask's place in the band.
bool is_cut(const Band& band, const cv::Point& corner, const Outline& outline) {
  const int width = outline.right - outline.left;
  const auto middle = static_cast<std::size_t>(std::min(
      band.pale.cols - 1, corner.x + (outline.left + outline.right) / 2));
  const double top = std::min(outline.top.at(0), outline.top.at(width));
  const double bottom =
      std::max(outline.bottom.at(0), outline.bottom.at(width));
  return corner.y + top <= std::max(kBlurredTop, band.top[middle]) + 1 ||
         corner.y + bottom >= band.bottom[middle] - 1;
}

// The share of the spec's `over` colors above a quad.
double share_over(const cv::Mat& picture, cv::Size game,
                  const UprightQuad& quad, const UprightQuadsSpec& spec) {
  const double height =
      (quad.bottom[0] - quad.top[0] + quad.bottom[1] - quad.top[1]) / 2;
  const double top = std::min(quad.top[0], quad.top[1]);
  const cv::Point first(static_cast<int>(quad.left),
                        static_cast<int>(std::max(0.0, top - height)));
  const cv::Point end(static_cast<int>(quad.right),
                      std::max(1, static_cast<int>(top)));
  cv::Mat area = crop(picture, game, cv::Rect(first, end));
  if (area.empty()) {
    return 0;
  }
  if (spec.over_hsv) {
    cv::Mat hsv;
    cv::cvtColor(area, hsv, cv::COLOR_BGR2HSV);
    area = hsv;
  }
  cv::Mat colored(area.size(), CV_8U, cv::Scalar(0));
  for (const ColorRange& range : spec.over) {
    colored |= range_mask(area, range, spec.over_hsv);
  }
  return cv::countNonZero(colored) / static_cast<double>(colored.total());
}

// The quad of one region, in game pixels, when it has one.
std::optional<UprightQuad> quad_of(const Band& band, PaleRegions& regions,
                                   int root, const UprightQuadsSpec& spec) {
  const PaleRegions::Region& region = regions.region(root);
  const cv::Point span = region.last - region.first;  // one less than its size
  if (region.cut || span.y + 1 < spec.min_height * spec.scale ||
      span.x + 1 < kMinColumns) {
    return std::nullopt;
  }
  const cv::Mat mask = regions.filled(root);
  const std::optional<Outline> outline = fit_outline(mask);
  const cv::Point corner = region.first - cv::Point(1, 1);
  if (!outline || is_cut(band, corner, *outline)) {
    return std::nullopt;
  }
  UprightQuad quad;
  quad.fit = overlap(mask, *outline);
  if (quad.fit < spec.min_fit) {
    return std::nullopt;
  }
  const double width = outline->right - outline->left;
  const auto game_x = [&](double x) {
    return band.origin.x + (corner.x + x) / spec.scale;
  };
  const auto game_y = [&](double y) {
    return band.origin.y + (corner.y + y) / spec.scale;
  };
  quad.left = game_x(outline->left);
  quad.right = game_x(outline->right);
  quad.top = {game_y(outline->top.at(0)), game_y(outline->top.at(width))};
  quad.bottom = {game_y(outline->bottom.at(0)),
                 game_y(outline->bottom.at(width))};
  return quad;
}

// The band's pixels by the highest level they reach, the lowest level first.
std::vector<std::vector<int>> pixels_by_level(const Band& band,
                                              const UprightQuadsSpec& spec) {
  std::vector<std::vector<int>> pixels(static_cast<std::size_t>(
      (kPalest - spec.first_level) / spec.level_step + 1));
  for (int y = 0; y < band.pale.rows; y++) {
    const std::uint8_t* row = band.pale.ptr(y);
    for (int x = 0; x < band.pale.cols; x++) {
      const auto column = static_cast<std::size_t>(x);
      if (y >= band.top[column] && y < band.bottom[column] &&
          row[x] >= spec.first_level) {
        pixels[static_cast<std::size_t>((row[x] - spec.first_level) /
                                        spec.level_step)]
            .push_back(y * band.pale.cols + x);
      }
    }
  }
  return pixels;
}

}  // namespace

UprightQuads upright_quads(const cv::Mat& picture, cv::Size game,
                           const cv::Rect& box, const UprightQuadsSpec& spec) {
  UprightQuads found;
  const std::optional<Band> band = band_near_line(picture, game, box, spec);
  if (!band) {
    return found;
  }
  const std::vector<std::vector<int>> pixels = pixels_by_level(*band, spec);
  PaleRegions regions(*band);
  for (std::size_t step = pixels.size(); step-- > 0;) {
    for (const int pixel : pixels[step]) {
      regions.add(pixel);
    }
    // Only a region that grew at this level can give a new quad.
    std::vector<int> grown;
    for (const int pixel : pixels[step]) {
      grown.push_back(regions.root(pixel));
    }
    std::sort(grown.begin(), grown.end());
    grown.erase(std::unique(grown.begin(), grown.end()), grown.end());
    for (const int root : grown) {
      if (std::optional<UprightQuad> quad =
              quad_of(*band, regions, root, spec)) {
        quad->level =
            spec.first_level + static_cast<int>(step) * spec.level_step;
        if (!spec.over.empty()) {
          quad->over = share_over(picture, game, *quad, spec);
        }
        found.quads.push_back(*quad);
      }
    }
  }
  return found;
}

}  // namespace gamepilot
