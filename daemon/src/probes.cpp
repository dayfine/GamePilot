#include "probes.h"

#include <algorithm>
#include <cmath>
#include <opencv2/imgproc.hpp>

namespace gamepilot {

namespace {

// OpenCV channels are B, G, R; results are R, G, B.
std::array<double, 3> rgb_of(const cv::Scalar& bgr) {
  return {bgr[2], bgr[1], bgr[0]};
}

cv::Scalar bgr_of(const std::array<std::uint8_t, 3>& rgb) {
  return cv::Scalar(rgb[2], rgb[1], rgb[0]);
}

}  // namespace

const std::vector<std::string>& probe_kinds() {
  static const std::vector<std::string> kinds = {
      std::string(kColorStatsKind),    std::string(kTemplateMatchKind),
      std::string(kTemplateNccKind),   std::string(kColorCountKind),
      std::string(kLineSharesKind),    std::string(kFindKind),
      std::string(kGrayPixelsKind),    std::string(kMotionFlowKind),
      std::string(kKeyframeMatchKind), std::string(kCameraPlaceKind),
      std::string(kUprightQuadsKind),  std::string(kOcrKind),
      std::string(kPixelShiftsKind)};
  return kinds;
}

bool is_known_probe_kind(std::string_view kind) {
  const auto& kinds = probe_kinds();
  return std::find(kinds.begin(), kinds.end(), kind) != kinds.end();
}

ColorStats color_stats(const cv::Mat& bgr, const cv::Rect& pixels) {
  cv::Scalar mean;
  cv::Scalar stddev;
  cv::meanStdDev(bgr(pixels), mean, stddev);
  return ColorStats{rgb_of(mean), rgb_of(stddev)};
}

TemplateMatch template_match(const cv::Mat& image,
                             const cv::Mat& template_image,
                             const cv::Rect& pixels, const cv::Mat& compared) {
  constexpr double kChannelMax = 255;
  cv::Mat differences;
  cv::matchTemplate(image(pixels), template_image, differences, cv::TM_SQDIFF,
                    compared);
  double min_difference = 0;
  cv::Point best;
  cv::minMaxLoc(differences, &min_difference, nullptr, &best, nullptr);
  const double compared_pixels =
      compared.empty() ? static_cast<double>(template_image.total())
                       : static_cast<double>(cv::countNonZero(compared));
  const double samples = compared_pixels * template_image.channels();
  TemplateMatch match;
  // OpenCV may sum in the frequency domain and land a hair below 0.
  match.score = std::clamp(
      min_difference / (samples * kChannelMax * kChannelMax), 0.0, 1.0);
  match.x = pixels.x + best.x;
  match.y = pixels.y + best.y;
  return match;
}

TemplateNcc template_ncc(const cv::Mat& bgr, const cv::Mat& template_gray,
                         const cv::Rect& pixels) {
  cv::Mat gray;
  cv::cvtColor(bgr(pixels), gray, cv::COLOR_BGR2GRAY);
  cv::Mat scores;
  cv::matchTemplate(gray, template_gray, scores, cv::TM_CCOEFF_NORMED);
  double max_score = 0;
  cv::Point best;
  cv::minMaxLoc(scores, nullptr, &max_score, nullptr, &best);
  TemplateNcc match;
  match.score =
      std::isfinite(max_score) ? std::clamp(max_score, -1.0, 1.0) : 0.0;
  match.x = pixels.x + best.x;
  match.y = pixels.y + best.y;
  return match;
}

cv::Mat ink_mask(const cv::Mat& bgr, const ColorRange& ink) {
  cv::Mat mask;
  cv::inRange(bgr, bgr_of(ink.min), bgr_of(ink.max), mask);
  return mask;
}

TemplateMatch mask_match(const cv::Mat& bgr, const cv::Mat& template_mask,
                         const cv::Rect& pixels, const ColorRange& ink,
                         const cv::Mat& compared) {
  const cv::Mat box_mask = ink_mask(bgr(pixels), ink);
  TemplateMatch match =
      template_match(box_mask, template_mask,
                     cv::Rect(0, 0, pixels.width, pixels.height), compared);
  match.x += pixels.x;
  match.y += pixels.y;
  return match;
}

cv::Mat whole_pixels(const cv::Mat& template_mask) {
  constexpr int kInk = 255;
  cv::Mat blank;
  cv::Mat ink;
  cv::compare(template_mask, 0, blank, cv::CMP_EQ);
  cv::compare(template_mask, kInk, ink, cv::CMP_EQ);
  cv::Mat whole = (blank | ink) / kInk;
  return whole;
}

ColorCount color_count(const cv::Mat& bgr, const cv::Rect& pixels,
                       const ColorRange& range) {
  const cv::Mat region = bgr(pixels);
  cv::Mat in_range;
  cv::inRange(region, bgr_of(range.min), bgr_of(range.max), in_range);
  const int count = cv::countNonZero(in_range);
  ColorCount result;
  result.fraction = static_cast<double>(count) / pixels.area();
  if (count > 0) {
    result.mean = rgb_of(cv::mean(region, in_range));
  }
  return result;
}

bool passes(const PixelTest& test, int r, int g, int b) {
  for (const ChannelComparison& comparison : test) {
    const int sum = comparison.weights[0] * r + comparison.weights[1] * g +
                    comparison.weights[2] * b;
    bool holds = false;
    switch (comparison.op) {
      case ChannelComparison::Op::kGreater:
        holds = sum > comparison.value;
        break;
      case ChannelComparison::Op::kGreaterEqual:
        holds = sum >= comparison.value;
        break;
      case ChannelComparison::Op::kLess:
        holds = sum < comparison.value;
        break;
      case ChannelComparison::Op::kLessEqual:
        holds = sum <= comparison.value;
        break;
    }
    if (!holds) {
      return false;
    }
  }
  return true;
}

LineShares line_shares(const cv::Mat& bgr, const cv::Rect& pixels,
                       const PixelTest& test) {
  const cv::Mat region = bgr(pixels);
  std::vector<int> per_row(static_cast<std::size_t>(region.rows), 0);
  std::vector<int> per_column(static_cast<std::size_t>(region.cols), 0);
  for (int y = 0; y < region.rows; y++) {
    const auto* row = region.ptr<cv::Vec3b>(y);
    for (int x = 0; x < region.cols; x++) {
      const cv::Vec3b& pixel = row[x];
      if (passes(test, pixel[2], pixel[1], pixel[0])) {
        per_row[static_cast<std::size_t>(y)]++;
        per_column[static_cast<std::size_t>(x)]++;
      }
    }
  }
  LineShares shares;
  for (const int count : per_row) {
    shares.rows.push_back(static_cast<double>(count) / region.cols);
  }
  for (const int count : per_column) {
    shares.columns.push_back(static_cast<double>(count) / region.rows);
  }
  return shares;
}

GrayPixels gray_pixels(const cv::Mat& bgr, const cv::Rect& pixels,
                       cv::Size game_size) {
  cv::Mat region = bgr(pixels);
  cv::Mat resized;
  if (region.size() == game_size) {
    resized = region;
  } else {
    cv::resize(region, resized, game_size, 0, 0, cv::INTER_AREA);
  }
  cv::Mat gray;
  cv::cvtColor(resized, gray, cv::COLOR_BGR2GRAY);
  GrayPixels result;
  result.width = gray.cols;
  result.height = gray.rows;
  result.pixels.reserve(static_cast<std::size_t>(gray.total()));
  for (int y = 0; y < gray.rows; y++) {
    const auto* row = gray.ptr<std::uint8_t>(y);
    result.pixels.append(reinterpret_cast<const char*>(row),
                         static_cast<std::size_t>(gray.cols));
  }
  return result;
}

cv::Mat scale_template(const cv::Mat& template_image, cv::Size size) {
  if (template_image.size() == size) {
    return template_image;
  }
  cv::Mat scaled;
  cv::resize(template_image, scaled, size, 0, 0, cv::INTER_AREA);
  return scaled;
}

namespace {

double median_of(std::vector<double> values) {
  if (values.empty()) {
    return 0.0;
  }
  std::sort(values.begin(), values.end());
  const std::size_t mid = values.size() / 2;
  if (values.size() % 2 == 1) {
    return values[mid];
  }
  return 0.5 * (values[mid - 1] + values[mid]);
}

MotionFlowResult warmup_motion_flow(const MotionFlowSpec& spec) {
  MotionFlowResult result;
  if (spec.include_cells) {
    const auto count =
        static_cast<std::size_t>(spec.grid.rows * spec.grid.cols);
    result.cells = std::vector<MotionFlowCell>(count);
  }
  return result;
}

}  // namespace

std::optional<MotionFlowResult> motion_flow(const cv::Mat& bgr,
                                            const cv::Rect& pixels,
                                            const MotionFlowSpec& spec,
                                            MotionFlowState& state,
                                            double t_ms) {
  if (state.prev_t_ms && (t_ms - *state.prev_t_ms < spec.min_dt_ms)) {
    return std::nullopt;
  }

  cv::Mat gray_u8;
  cv::cvtColor(bgr(pixels), gray_u8, cv::COLOR_BGR2GRAY);
  cv::Mat resized;
  if (gray_u8.size() == state.scaled_size) {
    resized = gray_u8;
  } else {
    cv::resize(gray_u8, resized, state.scaled_size, 0, 0, cv::INTER_AREA);
  }
  cv::Mat curr_gray;
  resized.convertTo(curr_gray, CV_32F);

  if (!state.prev_t_ms || state.prev_gray.size() != curr_gray.size()) {
    state.prev_gray = std::move(curr_gray);
    state.prev_t_ms = t_ms;
    return warmup_motion_flow(spec);
  }

  const int rows = spec.grid.rows;
  const int cols = spec.grid.cols;
  const int cell_w = state.cell_size.width;
  const int cell_h = state.cell_size.height;
  const double norm_x = spec.scale * state.picture_w_px;
  const double norm_y = spec.scale * state.picture_h_px;

  std::vector<double> dxs;
  std::vector<double> dys;
  std::vector<double> speeds;
  std::vector<double> responses;
  std::vector<double> left_dx;
  std::vector<double> right_dx;
  std::vector<double> top_dy;
  std::vector<double> bottom_dy;
  std::vector<MotionFlowCell> cells;

  const auto n_cells = static_cast<std::size_t>(rows * cols);
  dxs.reserve(n_cells);
  dys.reserve(n_cells);
  speeds.reserve(n_cells);
  responses.reserve(n_cells);
  if (spec.include_cells) {
    cells.reserve(n_cells);
  }

  double sum_dx = 0.0;
  double sum_dy = 0.0;
  double sum_mag = 0.0;

  for (int r = 0; r < rows; r++) {
    for (int c = 0; c < cols; c++) {
      const cv::Rect cell_rect(c * cell_w, r * cell_h, cell_w, cell_h);
      double resp = 0.0;
      const cv::Point2d shift = cv::phaseCorrelate(
          state.prev_gray(cell_rect), curr_gray(cell_rect), state.hann, &resp);
      const double px = std::isfinite(shift.x) ? shift.x : 0.0;
      const double py = std::isfinite(shift.y) ? shift.y : 0.0;
      const double clamped_resp =
          std::isfinite(resp) ? std::clamp(resp, 0.0, 1.0) : 0.0;
      const double dx = px / norm_x;
      const double dy = py / norm_y;
      const double mag = std::hypot(dx, dy);

      dxs.push_back(dx);
      dys.push_back(dy);
      speeds.push_back(mag);
      responses.push_back(clamped_resp);
      sum_dx += dx;
      sum_dy += dy;
      sum_mag += mag;

      if (cols >= 2) {
        if (c < cols / 2) {
          left_dx.push_back(dx);
        } else if (c >= (cols + 1) / 2) {
          right_dx.push_back(dx);
        }
      }
      if (rows >= 2) {
        if (r < rows / 2) {
          top_dy.push_back(dy);
        } else if (r >= (rows + 1) / 2) {
          bottom_dy.push_back(dy);
        }
      }
      if (spec.include_cells) {
        cells.push_back(MotionFlowCell{dx, dy, clamped_resp});
      }
    }
  }

  MotionFlowResult result;
  result.dx = median_of(std::move(dxs));
  result.dy = median_of(std::move(dys));
  result.speed = median_of(std::move(speeds));
  double div = 0.0;
  if (!left_dx.empty() && !right_dx.empty()) {
    div += median_of(std::move(right_dx)) - median_of(std::move(left_dx));
  }
  if (!top_dy.empty() && !bottom_dy.empty()) {
    div += median_of(std::move(bottom_dy)) - median_of(std::move(top_dy));
  }
  result.div = div;
  result.response = median_of(std::move(responses));
  constexpr double kMinCoherenceDenom = 1e-9;
  result.coherence =
      sum_mag < kMinCoherenceDenom
          ? 0.0
          : std::clamp(std::hypot(sum_dx, sum_dy) / sum_mag, 0.0, 1.0);
  result.dt_ms = std::max(0.0, t_ms - *state.prev_t_ms);
  if (spec.include_cells) {
    result.cells = std::move(cells);
  }

  state.prev_gray = std::move(curr_gray);
  state.prev_t_ms = t_ms;
  return result;
}

}  // namespace gamepilot
