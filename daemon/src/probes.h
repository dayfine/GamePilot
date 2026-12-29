// Probes: pixels in, numbers out, on a pixel rectangle of a BGR frame. No
// thresholds; the program judges the numbers. Mapping a client's box onto the
// frame is probe_evaluation's job.

#pragma once

#include <array>
#include <cstdint>
#include <opencv2/core.hpp>
#include <optional>
#include <string>
#include <string_view>
#include <variant>
#include <vector>

#include "keyframe_match.h"
#include "pixel_shifts.h"
#include "viewport.h"

namespace gamepilot {

struct ColorStats {
  std::array<double, 3> mean{};    // r, g, b, 0..255
  std::array<double, 3> stddev{};  // r, g, b
};

// The best placement of a template inside a box.
struct TemplateMatch {
  // Mean squared difference per pixel and channel, divided by 255^2: 0 for
  // identical pixels, 1 for every channel as far off as it can be.
  double score = 0;
  // Top-left corner of the placement: frame pixels from template_match,
  // normalized to the game picture in a probe result.
  double x = 0;
  double y = 0;
};

// The best placement of a template inside a box, scored with TM_CCOEFF_NORMED
// on grayscale (higher is better, -1..1).
struct TemplateNcc {
  double score = 0;
  // Top-left corner of the placement: frame pixels from template_ncc,
  // normalized to the game picture in a probe result.
  double x = 0;
  double y = 0;
};

// An inclusive per-channel range: r, g, b, 0..255.
struct ColorRange {
  std::array<std::uint8_t, 3> min{};
  std::array<std::uint8_t, 3> max{};
};

// The pixels of a box inside a color range.
struct ColorCount {
  double fraction = 0;  // pixels in range / pixels in the box
  // r, g, b mean of the pixels in range; nullopt when there are none.
  std::optional<std::array<double, 3>> mean;
};

// One linear comparison on a pixel's channels:
// weights[0] * r + weights[1] * g + weights[2] * b <op> value, in integers.
// The fork's PixelShares tests (PokemonLZA_PixelShares.cpp,
// PokemonLZA_ControlsHintDetector.cpp) are conjunctions of these, e.g.
// b > r + 60 is {-1, 0, 1} > 60.
struct ChannelComparison {
  enum class Op { kGreater, kGreaterEqual, kLess, kLessEqual };
  std::array<int, 3> weights{};  // r, g, b
  Op op = Op::kGreater;
  int value = 0;
};

// A pixel passes when every comparison holds (none: every pixel passes).
using PixelTest = std::vector<ChannelComparison>;

// The share of a box's pixels that pass a PixelTest, per row (top to bottom)
// and per column (left to right) of the box's frame pixels.
struct LineShares {
  std::vector<double> rows;
  std::vector<double> columns;
};

// One blob of core.find@1: a 4-connected region of pixels in one filter's
// range, as the fork's waterfill finds them. Geometry is in frame pixels here;
// the probe result converts it to game pixels.
struct Blob {
  int filter = 0;  // the index of the filter whose range made it
  cv::Rect box;    // its bounding box, frame pixels
  int area = 0;    // its pixels
  // With a margin: the filter's pixels within the margin around the box
  // (clipped to the probe's box) and not in the blob, over area.
  std::optional<double> stray;
  // With a template: the fork's ExactImageMatcher::rmsd of the box's pixels.
  std::optional<double> score;
  // With a shape: the blob's overlap with the shape over their union.
  std::optional<double> overlap;
  // With a ground: the share of the ring around the box (the box grown by the
  // ground's margin, clipped to the probe's box, less the box) in its
  // ranges; or, with ground_under, the share of the box's columns with ground
  // right under it.
  std::optional<double> ground;
};

struct FindResult {
  std::vector<Blob> blobs;
  // Frame pixels per game pixel, to report blobs in game pixels.
  double x_scale = 1;
  double y_scale = 1;
  // The picture's top-left corner in frame pixels.
  double picture_x = 0;
  double picture_y = 0;
};

// A box's pixels as 8-bit grayscale (OpenCV BGR2GRAY), in game pixels, row by
// row: width * height bytes.
struct GrayPixels {
  int width = 0;
  int height = 0;
  std::string pixels;
};

// Grid dimensions for core.motion_flow@1 (each in 1..4).
struct MotionFlowGrid {
  int cols = 2;
  int rows = 2;
};

// Settings for core.motion_flow@1.
struct MotionFlowSpec {
  double scale = 0.25;
  MotionFlowGrid grid{2, 2};
  double min_dt_ms = 0.0;
  bool include_cells = false;
};

// One grid cell's optical-flow reading, row-major, picture-normalized.
struct MotionFlowCell {
  double dx = 0;
  double dy = 0;
  double response = 0;
};

// core.motion_flow@1 result: picture-normalized optical flow aggregated over
// the cell grid, plus optional row-major per-cell readings.
struct MotionFlowResult {
  double dx = 0;
  double dy = 0;
  double speed = 0;
  double div = 0;
  double response = 0;
  double coherence = 0;
  double dt_ms = 0;
  std::optional<std::vector<MotionFlowCell>> cells;
};

// Per-probe cached state for core.motion_flow@1 (the first temporal probe).
struct MotionFlowState {
  cv::Mat prev_gray;  // CV_32F, scaled_size
  std::optional<double> prev_t_ms;
  cv::Mat hann;  // CV_32F, cell_size, built once at map_probe
  cv::Size scaled_size;
  cv::Size cell_size;
  double picture_w_px = 0;
  double picture_h_px = 0;

  void reset() {
    prev_gray.release();
    prev_t_ms.reset();
  }
};

// Settings for core.camera_place@1. "Work pixels" are those of the picture
// resized to work_width.
struct CameraPlaceSpec {
  std::vector<std::string> maps;  // probe.upload_point_map hashes
  // Picture-relative boxes left out of the probe's box (the player, the
  // minimap).
  std::vector<Box> exclude;
  double focal = 0;      // focal length as a share of the picture's width
  int work_width = 640;  // height by the picture's aspect
  int features = 2500;   // SIFT's nfeatures
  double contrast = 0.008;     // SIFT's contrastThreshold
  double edge = 15;            // SIFT's edgeThreshold
  double clahe = 3.5;          // CLAHE's clip limit, on 8 x 8 tiles
  double ratio = 0.85;         // Lowe's ratio test
  double ransac_px = 8;        // RANSAC reprojection threshold, work pixels
  // Each round fits the camera to the features found within this many work
  // pixels of where the round before shows each point.
  std::vector<double> guide_px{14, 7, 4};
  double guide_distance = 330;  // farthest descriptor such a feature may have
  double inlier_px = 3;         // misfit under which a match counts
  double min_dt_ms = 0;  // pictures closer than this to the last are skipped
};

// A camera in a map's own axes and units: x right, y down, z ahead.
struct CameraPlaceHit {
  double x = 0;
  double y = 0;
  double z = 0;
  double yaw = 0;   // degrees, right positive
  double tilt = 0;  // degrees, down positive
  // Points seen within inlier_px of where this camera shows them.
  int inliers = 0;
  // First matches (before the guided rounds) one camera explains, and the most
  // that another explains among those the hit does not.
  int matched = 0;
  int rival = 0;
  double roll = 0;  // degrees the first camera was rolled
  // Standard deviations of x, y, z, yaw and tilt from the matches' scatter;
  // the map's own error is not in them.
  std::array<double, 5> sd{};
};

struct CameraPlace {
  // The picture read, which an earlier frame may have brought.
  std::int64_t seq = 0;
  double t_ms = 0;
  // One per map, in order; nullopt where no camera fits.
  std::vector<std::optional<CameraPlaceHit>> hits;
};

// core.upright_quads@1: a figure near the line, in game pixels of the picture.
// Not cut by the box's sides or the search's bottom, nor by its top under the
// figure's middle. The same figure can come at several levels.
struct UprightQuad {
  double left = 0;
  double right = 0;
  std::array<double, 2> top{};     // y at the left and at the right side
  std::array<double, 2> bottom{};  // the same
  int level = 0;                   // the region's pixels are at least this pale
  // The region with its holes filled against the quad: pixels in both over
  // pixels in either.
  double fit = 0;
  // The share of `over`'s colors in the quad's own height right above it.
  std::optional<double> over;
};

struct UprightQuads {
  std::vector<UprightQuad> quads;  // the palest level first
};

// Settings for core.ocr@1.
struct OcrSpec {
  bool invert = false;   // read the negative: light text on a coloured ground
  double min_dt_ms = 0;  // pictures closer than this to the last are skipped
};

// core.ocr@1: the line of text in the box.
struct OcrText {
  // The picture read, which an earlier frame may have brought.
  std::int64_t seq = 0;
  double t_ms = 0;
  std::string text;       // UTF-8, empty when the model sees none
  double confidence = 0;  // the characters' mean probability, 0 for no text
};

// Settings for core.pixel_shifts@1. "Work pixels" are those of the picture
// resized to work_width.
struct PixelShiftsProbeSpec {
  int work_width = 320;    // height by the picture's aspect
  double min_dt_ms = 0;    // pictures closer than this to the last are skipped
  PixelShiftsSpec shifts;  // step in work pixels
};

struct PixelShiftsReading {
  // The newer of the two pictures, which an earlier frame may have brought.
  std::int64_t seq = 0;
  double t_ms = 0;
  double dt_ms = 0;    // from the older one to it
  PixelShifts shifts;  // in work pixels
};

using ProbeResult =
    std::variant<ColorStats, TemplateMatch, TemplateNcc, ColorCount, LineShares,
                 FindResult, GrayPixels, MotionFlowResult, KeyframeMatch,
                 CameraPlace, UprightQuads, OcrText, PixelShiftsReading>;

inline constexpr std::string_view kColorStatsKind = "core.color_stats@1";
inline constexpr std::string_view kTemplateMatchKind = "core.template_match@1";
inline constexpr std::string_view kTemplateNccKind = "core.template_ncc@1";
inline constexpr std::string_view kColorCountKind = "core.color_count@1";
inline constexpr std::string_view kLineSharesKind = "core.line_shares@1";
inline constexpr std::string_view kFindKind = "core.find@1";
inline constexpr std::string_view kGrayPixelsKind = "core.gray_pixels@1";
inline constexpr std::string_view kMotionFlowKind = "core.motion_flow@1";
inline constexpr std::string_view kKeyframeMatchKind = "core.keyframe_match@1";
inline constexpr std::string_view kCameraPlaceKind = "core.camera_place@1";
inline constexpr std::string_view kUprightQuadsKind = "core.upright_quads@1";
inline constexpr std::string_view kOcrKind = "core.ocr@1";
inline constexpr std::string_view kPixelShiftsKind = "core.pixel_shifts@1";

// The probe kinds this daemon evaluates, for hello and subscribe.
const std::vector<std::string>& probe_kinds();
bool is_known_probe_kind(std::string_view kind);

// core.color_stats@1: per-channel mean and stddev of a BGR frame over the
// pixels.
ColorStats color_stats(const cv::Mat& bgr, const cv::Rect& pixels);

// core.template_match@1: the template's best placement fully inside the pixels
// (which must be at least the template's size), scored with OpenCV TM_SQDIFF /
// (w * h * channels * 255^2). The image and the template have the same
// channels: BGR, or one for masks. x, y are frame pixels. Not TM_SQDIFF_NORMED:
// that divides by the template's energy and scores a flat black template 1 on
// an exact match.
// With `compared` (a one-channel CV_8U mask of the template's size, 1 for a
// pixel compared, 0 for one left out), only those pixels count and the score
// divides by their number instead of w * h.
TemplateMatch template_match(const cv::Mat& image,
                             const cv::Mat& template_image,
                             const cv::Rect& pixels,
                             const cv::Mat& compared = cv::Mat());

// core.template_ncc@1: best grayscale zero-mean normalized cross-correlation
// (OpenCV TM_CCOEFF_NORMED) of a one-channel grayscale template inside `pixels`
// of a BGR frame. Score is clamped to [-1, 1] (0 if non-finite). x, y are frame
// pixels.
TemplateNcc template_ncc(const cv::Mat& bgr, const cv::Mat& template_gray,
                         const cv::Rect& pixels);

// The pixels of a BGR image inside the ink range as an 8-bit mask: 255 where
// every channel is in range, 0 elsewhere.
cv::Mat ink_mask(const cv::Mat& bgr, const ColorRange& ink);

// core.template_match@1 with ink: template_match of the box's ink mask against
// a template mask (ink_mask of the template, then scaled). With binary masks
// the score is the fraction of template pixels whose mask differs.
// `compared` as for template_match.
TemplateMatch mask_match(const cv::Mat& bgr, const cv::Mat& template_mask,
                         const cv::Rect& pixels, const ColorRange& ink,
                         const cv::Mat& compared = cv::Mat());

// The whole pixels of a scaled template mask, for skip_seams: 1 where the mask
// is 0 or 255, 0 on a seam pixel, which straddles two game pixels and holds a
// blend. A binary box mask can only half agree with a blend, so a seam costs
// about 1/4 whatever the frame shows there.
cv::Mat whole_pixels(const cv::Mat& template_mask);

// core.color_count@1: how many of the pixels lie inside the range, and their
// mean color.
ColorCount color_count(const cv::Mat& bgr, const cv::Rect& pixels,
                       const ColorRange& range);

// Whether a pixel's channels (r, g, b) pass every comparison.
bool passes(const PixelTest& test, int r, int g, int b);

// core.line_shares@1: the share of the pixels passing `test`, per row and per
// column of the box.
LineShares line_shares(const cv::Mat& bgr, const cv::Rect& pixels,
                       const PixelTest& test);

// core.gray_pixels@1: the pixels of a BGR frame inside `pixels`, resized to
// `game_size` with INTER_AREA (unchanged when it already has that size) and
// converted to 8-bit grayscale, so a crop of them is a template in game pixels.
GrayPixels gray_pixels(const cv::Mat& bgr, const cv::Rect& pixels,
                       cv::Size game_size);

// core.motion_flow@1: grid Hann-windowed cv::phaseCorrelate between the
// cached previous grayscale ROI in `state` and the current frame at `t_ms`.
// Returns std::nullopt when `prev_t_ms` is set and `t_ms - *prev_t_ms <
// spec.min_dt_ms`, leaving `state` unchanged. On the first frame (or after
// reset/size change), updates `state` and returns a zeroed warm-up reading.
std::optional<MotionFlowResult> motion_flow(const cv::Mat& bgr,
                                            const cv::Rect& pixels,
                                            const MotionFlowSpec& spec,
                                            MotionFlowState& state,
                                            double t_ms);

// A template (BGR or a mask) given in game pixels, resized to `size` frame
// pixels with INTER_AREA (unchanged when it already has that size).
cv::Mat scale_template(const cv::Mat& template_image, cv::Size size);

}  // namespace gamepilot
