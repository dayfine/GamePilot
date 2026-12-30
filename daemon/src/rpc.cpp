#include "rpc.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <initializer_list>
#include <limits>
#include <optional>
#include <string_view>
#include <type_traits>
#include <utility>
#include <variant>

#include "base64.h"
#include "keep_awake.h"

namespace gamepilot {

namespace {

const pa::JsonValue& require(const pa::JsonObject& params, const char* key) {
  const pa::JsonValue* value = params.get_value(key);
  if (value == nullptr) {
    throw RpcError(kInvalidParams, std::string("missing param: ") + key);
  }
  return *value;
}

std::string require_string(const pa::JsonObject& params, const char* key) {
  const std::string* value = require(params, key).to_string();
  if (value == nullptr) {
    throw RpcError(kInvalidParams,
                   std::string("param must be a string: ") + key);
  }
  return *value;
}

// The bytes of a base64 param.
std::string require_base64(const pa::JsonObject& params, const char* key) {
  std::optional<std::string> bytes = decode_base64(require_string(params, key));
  if (!bytes) {
    throw RpcError(kInvalidParams,
                   std::string(key) + " must be padded base64");
  }
  return std::move(*bytes);
}

double require_number(const pa::JsonObject& params, const char* key) {
  const pa::JsonValue& value = require(params, key);
  if (!value.is_float()) {
    throw RpcError(kInvalidParams,
                   std::string("param must be a number: ") + key);
  }
  return value.to_double_default();
}

double optional_ms(const pa::JsonObject& params, const char* key) {
  if (params.get_value(key) == nullptr) {
    return 0;
  }
  const double ms = require_number(params, key);
  if (!(ms >= 0)) {
    throw RpcError(kInvalidParams, std::string("param must be >= 0: ") + key);
  }
  return ms;
}

const pa::JsonArray& require_array(const pa::JsonObject& params,
                                   const char* key) {
  const pa::JsonArray* value = require(params, key).to_array();
  if (value == nullptr) {
    throw RpcError(kInvalidParams,
                   std::string("param must be an array: ") + key);
  }
  return *value;
}

const pa::JsonObject& require_object(const pa::JsonValue& value,
                                     const char* what) {
  const pa::JsonObject* object = value.to_object();
  if (object == nullptr) {
    throw RpcError(kInvalidParams, std::string(what) + " must be an object");
  }
  return *object;
}

// Rounds to 1 / scale (scale 10: one decimal) so lines stay short.
// Avoids -0.0 so identical zero readings compare equal in SentResults.
double round_to(double value, double scale) {
  const double rounded = std::round(value * scale) / scale;
  return rounded == 0.0 ? 0.0 : rounded;
}

// An [r, g, b] param of integers 0..255.
std::array<std::uint8_t, 3> require_rgb(const pa::JsonObject& params,
                                        const char* key) {
  const pa::JsonArray& values = require_array(params, key);
  constexpr std::int64_t kChannelMax = 255;
  std::array<std::uint8_t, 3> rgb{};
  bool ok = values.size() == rgb.size();
  for (std::size_t c = 0; ok && c < rgb.size(); c++) {
    const pa::JsonValue& value = values[c];
    const std::int64_t channel = value.to_integer_default(-1);
    ok = value.is_integer() && channel >= 0 && channel <= kChannelMax;
    rgb[c] = static_cast<std::uint8_t>(channel);
  }
  if (!ok) {
    throw RpcError(kInvalidParams,
                   std::string("param must be [r, g, b] in 0..255: ") + key);
  }
  return rgb;
}

// An optional [x, y] stick param, each a number in -1..1.
std::optional<StickPosition> optional_stick(const pa::JsonObject& params,
                                            const char* key) {
  if (params.get_value(key) == nullptr) {
    return std::nullopt;
  }
  const pa::JsonArray& values = require_array(params, key);
  bool ok = values.size() == 2;
  for (std::size_t i = 0; ok && i < values.size(); i++) {
    const double v = values[i].to_double_default(2);
    ok = values[i].is_float() && v >= -1 && v <= 1;
  }
  if (!ok) {
    throw RpcError(kInvalidParams,
                   std::string("param must be [x, y] in -1..1: ") + key);
  }
  return StickPosition{values[0].to_double_default(),
                       values[1].to_double_default()};
}

// `min` and `max`, [r, g, b] each, with min <= max per channel.
ColorRange require_color_range(const pa::JsonObject& params,
                               const std::string& probe_id) {
  const ColorRange range{require_rgb(params, "min"),
                         require_rgb(params, "max")};
  for (std::size_t c = 0; c < range.min.size(); c++) {
    if (range.min[c] > range.max[c]) {
      throw RpcError(kInvalidParams, "min must not exceed max: " + probe_id);
    }
  }
  return range;
}

// An integer param, required.
int require_int(const pa::JsonObject& params, const char* key) {
  const pa::JsonValue& value = require(params, key);
  if (!value.is_integer()) {
    throw RpcError(kInvalidParams,
                   std::string("param must be an integer: ") + key);
  }
  return static_cast<int>(value.to_integer_default(0));
}

// A number param >= 0 when present.
std::optional<double> optional_size(const pa::JsonObject& params,
                                    const char* key) {
  if (params.get_value(key) == nullptr) {
    return std::nullopt;
  }
  const double value = require_number(params, key);
  if (!(value >= 0)) {
    throw RpcError(kInvalidParams, std::string("param must be >= 0: ") + key);
  }
  return value;
}

// A [w, h] param of numbers >= 0 when present.
std::optional<std::array<double, 2>> optional_pair(const pa::JsonObject& params,
                                                   const char* key) {
  if (params.get_value(key) == nullptr) {
    return std::nullopt;
  }
  const pa::JsonArray& values = require_array(params, key);
  std::array<double, 2> pair{};
  bool ok = values.size() == pair.size();
  for (std::size_t i = 0; ok && i < pair.size(); i++) {
    ok = values[i].is_float() && values[i].to_double_default(-1) >= 0;
    pair[i] = values[i].to_double_default(0);
  }
  if (!ok) {
    throw RpcError(kInvalidParams,
                   std::string("param must be [w, h], each >= 0: ") + key);
  }
  return pair;
}

ChannelComparison::Op require_op(const pa::JsonObject& params) {
  const std::string op = require_string(params, "op");
  if (op == ">") {
    return ChannelComparison::Op::kGreater;
  }
  if (op == ">=") {
    return ChannelComparison::Op::kGreaterEqual;
  }
  if (op == "<") {
    return ChannelComparison::Op::kLess;
  }
  if (op == "<=") {
    return ChannelComparison::Op::kLessEqual;
  }
  throw RpcError(kInvalidParams, "op must be >, >=, < or <=: " + op);
}

// core.line_shares@1's `test`: one or more {weights: [r, g, b], op, value}.
PixelTest require_pixel_test(const pa::JsonObject& probe,
                             const std::string& probe_id) {
  PixelTest test;
  for (const pa::JsonValue& item : require_array(probe, "test")) {
    const pa::JsonObject& entry = require_object(item, "test");
    const pa::JsonArray& weights = require_array(entry, "weights");
    ChannelComparison comparison;
    bool ok = weights.size() == comparison.weights.size();
    for (std::size_t c = 0; ok && c < comparison.weights.size(); c++) {
      ok = weights[c].is_integer();
      comparison.weights[c] =
          static_cast<int>(weights[c].to_integer_default(0));
    }
    if (!ok) {
      throw RpcError(kInvalidParams,
                     "weights must be [r, g, b] integers: " + probe_id);
    }
    comparison.op = require_op(entry);
    comparison.value = require_int(entry, "value");
    test.push_back(comparison);
  }
  if (test.empty()) {
    throw RpcError(kInvalidParams, "test needs a comparison: " + probe_id);
  }
  return test;
}

// core.template_match@1's optional skip_seams: a boolean, and only with ink
// (without ink there are no masks, so no seams of one to skip).
bool optional_skip_seams(const pa::JsonObject& probe, const ProbeSpec& spec) {
  const pa::JsonValue* skip = probe.get_value("skip_seams");
  if (skip == nullptr) {
    return false;
  }
  if (!skip->is_boolean()) {
    throw RpcError(kInvalidParams, "skip_seams must be a boolean: " + spec.id);
  }
  if (!spec.ink) {
    throw RpcError(kInvalidParams, "skip_seams needs ink: " + spec.id);
  }
  return skip->to_boolean_default();
}

// One or more color ranges at `key`.
std::vector<ColorRange> require_ranges(const pa::JsonObject& params,
                                       const char* key,
                                       const std::string& probe_id) {
  std::vector<ColorRange> ranges;
  for (const pa::JsonValue& item : require_array(params, key)) {
    ranges.push_back(
        require_color_range(require_object(item, "filter"), probe_id));
  }
  if (ranges.empty()) {
    throw RpcError(kInvalidParams,
                   std::string(key) + " needs a range: " + probe_id);
  }
  return ranges;
}

// Whether the optional `space` of a probe's ranges is hsv; rgb when absent.
bool optional_hsv(const pa::JsonObject& probe, const std::string& probe_id) {
  if (probe.get_value("space") == nullptr) {
    return false;
  }
  const std::string space = require_string(probe, "space");
  if (space != "hsv" && space != "rgb") {
    throw RpcError(kInvalidParams, "space must be rgb or hsv: " + probe_id);
  }
  return space == "hsv";
}

// core.find@1's params.
FindSpec require_find(const pa::JsonObject& probe,
                      const std::string& probe_id) {
  FindSpec find;
  find.filters = require_ranges(probe, "filters", probe_id);
  find.min_area = require_number(probe, "min_area");
  find.max_area = optional_size(probe, "max_area");
  if (!(find.min_area >= 1) ||
      (find.max_area && *find.max_area < find.min_area)) {
    throw RpcError(kInvalidParams,
                   "min_area must be >= 1 and <= max_area: " + probe_id);
  }
  find.min_size = optional_pair(probe, "min_size");
  find.max_size = optional_pair(probe, "max_size");
  find.margin = optional_size(probe, "margin");
  if (probe.get_value("template") != nullptr) {
    find.template_hash = require_string(probe, "template");
  }
  if (probe.get_value("shape") != nullptr) {
    find.shape_hash = require_string(probe, "shape");
  }
  if (const pa::JsonValue* masked = probe.get_value("masked")) {
    if (!masked->is_boolean()) {
      throw RpcError(kInvalidParams, "masked must be a boolean: " + probe_id);
    }
    find.masked = masked->to_boolean_default();
  }
  find.hsv = optional_hsv(probe, probe_id);
  if (const pa::JsonValue* ground = probe.get_value("ground")) {
    const pa::JsonObject& object = require_object(*ground, "ground");
    for (const pa::JsonValue& item : require_array(object, "filters")) {
      find.ground.push_back(
          require_color_range(require_object(item, "filter"), probe_id));
    }
    find.ground_margin = require_number(object, "margin");
    if (find.ground.empty() || !(find.ground_margin >= 1)) {
      throw RpcError(kInvalidParams,
                     "ground needs a range and a margin >= 1: " + probe_id);
    }
  }
  find.ground_under = optional_size(probe, "ground_under");
  if (find.ground_under && find.ground.empty()) {
    throw RpcError(kInvalidParams, "ground_under needs ground: " + probe_id);
  }
  find.open = optional_pair(probe, "open");
  return find;
}

// core.motion_flow@1's optional settings.
MotionFlowSpec decode_motion_flow_spec(const pa::JsonObject& probe,
                                       const std::string& probe_id) {
  MotionFlowSpec spec;
  if (probe.get_value("scale") != nullptr) {
    spec.scale = require_number(probe, "scale");
    if (!std::isfinite(spec.scale) || !(spec.scale > 0.0) || spec.scale > 1.0) {
      throw RpcError(kInvalidParams, "scale must be in (0, 1]: " + probe_id);
    }
  }
  if (const pa::JsonValue* grid_val = probe.get_value("grid")) {
    const pa::JsonObject& grid = require_object(*grid_val, "grid");
    constexpr int kMinGrid = 1;
    constexpr int kMaxGrid = 4;
    spec.grid.cols = require_int(grid, "cols");
    spec.grid.rows = require_int(grid, "rows");
    if (spec.grid.cols < kMinGrid || spec.grid.cols > kMaxGrid ||
        spec.grid.rows < kMinGrid || spec.grid.rows > kMaxGrid) {
      throw RpcError(kInvalidParams,
                     "grid cols and rows must be in 1..4: " + probe_id);
    }
  }
  if (probe.get_value("min_dt_ms") != nullptr) {
    spec.min_dt_ms = require_number(probe, "min_dt_ms");
    if (!std::isfinite(spec.min_dt_ms) || spec.min_dt_ms < 0.0) {
      throw RpcError(kInvalidParams,
                     "min_dt_ms must be finite and >= 0: " + probe_id);
    }
  }
  if (const pa::JsonValue* inc = probe.get_value("include_cells")) {
    if (!inc->is_boolean()) {
      throw RpcError(kInvalidParams,
                     "include_cells must be a boolean: " + probe_id);
    }
    spec.include_cells = inc->to_boolean_default();
  }
  return spec;
}

// Refuses any key on a probe object that is not one of the four common keys
// (`id`, `kind`, `box`, `delivery`) or listed in `allowed` for its kind.
void reject_unknown_keys(const pa::JsonObject& probe,
                         const std::string& probe_id, const std::string& kind,
                         std::initializer_list<std::string_view> allowed) {
  static constexpr std::array<std::string_view, 4> kCommonKeys = {
      "id", "kind", "box", "delivery"};
  for (const auto& entry : probe) {
    const std::string& key = entry.first;
    const bool is_common =
        std::find(kCommonKeys.begin(), kCommonKeys.end(), key) !=
        kCommonKeys.end();
    const bool is_allowed =
        std::find(allowed.begin(), allowed.end(), key) != allowed.end();
    if (!is_common && !is_allowed) {
      throw RpcError(kInvalidParams, "unexpected field '" + key + "' for " +
                                         kind + ": " + probe_id);
    }
  }
}

void decode_template_match(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind,
                      {"template", "ink", "skip_seams"});
  spec.template_hash = require_string(probe, "template");
  if (const pa::JsonValue* ink = probe.get_value("ink")) {
    spec.ink = require_color_range(require_object(*ink, "ink"), spec.id);
  }
  spec.skip_seams = optional_skip_seams(probe, spec);
}

void decode_template_ncc(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind, {"template", "scale"});
  spec.template_hash = require_string(probe, "template");
  if (probe.get_value("scale") != nullptr) {
    spec.template_scale = require_number(probe, "scale");
    if (!std::isfinite(spec.template_scale) || !(spec.template_scale > 0.0)) {
      throw RpcError(kInvalidParams, "scale must be positive: " + spec.id);
    }
  }
}

void decode_gray_pixels(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind, {"scale"});
  if (probe.get_value("scale") != nullptr) {
    spec.pixels_scale = require_number(probe, "scale");
    if (!std::isfinite(spec.pixels_scale) || !(spec.pixels_scale > 0.0) ||
        spec.pixels_scale > 1.0) {
      throw RpcError(kInvalidParams, "scale must be in (0, 1]: " + spec.id);
    }
  }
}

void decode_find(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind,
                      {"filters", "min_area", "max_area", "min_size",
                       "max_size", "margin", "template", "shape", "masked",
                       "space", "ground", "ground_under", "open"});
  spec.find = require_find(probe, spec.id);
}

void decode_line_shares(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind, {"test"});
  spec.pixel_test = require_pixel_test(probe, spec.id);
}

void decode_color_count(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind, {"min", "max"});
  spec.color_range = require_color_range(probe, spec.id);
}

void decode_motion_flow(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind,
                      {"scale", "grid", "min_dt_ms", "include_cells"});
  spec.motion_flow = decode_motion_flow_spec(probe, spec.id);
}

Box require_unit_box(const pa::JsonValue& value, const std::string& probe_id) {
  const pa::JsonObject& object = require_object(value, "box");
  const Box box{require_number(object, "x"), require_number(object, "y"),
                require_number(object, "w"), require_number(object, "h")};
  if (!is_unit_box(box)) {
    throw RpcError(kInvalidParams,
                   "box must lie in 0..1 with w, h > 0: " + probe_id);
  }
  return box;
}

// A positive number at `key`, or `fallback` when it is absent.
double optional_positive(const pa::JsonObject& probe, const char* key,
                         double fallback, const std::string& probe_id) {
  if (probe.get_value(key) == nullptr) {
    return fallback;
  }
  const double value = require_number(probe, key);
  if (!std::isfinite(value) || !(value > 0.0)) {
    throw RpcError(kInvalidParams,
                   std::string(key) + " must be positive: " + probe_id);
  }
  return value;
}

// 1..8 strings at `key`: the hashes of what the client uploaded.
std::vector<std::string> require_hashes(const pa::JsonObject& probe,
                                        const char* key,
                                        const std::string& probe_id) {
  constexpr std::size_t kMaxHashes = 8;
  std::vector<std::string> hashes;
  for (const pa::JsonValue& item : require_array(probe, key)) {
    const std::string* hash = item.to_string();
    if (hash == nullptr) {
      throw RpcError(kInvalidParams,
                     std::string(key) + " must be hashes: " + probe_id);
    }
    hashes.push_back(*hash);
  }
  if (hashes.empty() || hashes.size() > kMaxHashes) {
    throw RpcError(kInvalidParams,
                   std::string(key) + " needs 1..8 hashes: " + probe_id);
  }
  return hashes;
}

std::vector<Box> optional_boxes(const pa::JsonObject& probe, const char* key,
                                const std::string& probe_id) {
  std::vector<Box> boxes;
  if (probe.get_value(key) != nullptr) {
    for (const pa::JsonValue& item : require_array(probe, key)) {
      boxes.push_back(require_unit_box(item, probe_id));
    }
  }
  return boxes;
}

// The settings core.keyframe_match@1 and core.camera_place@1 share, each left
// as it is when absent.
template <typename Spec>
void decode_feature_match(const pa::JsonObject& probe,
                          const std::string& probe_id, Spec& spec) {
  constexpr double kMinWorkWidth = 64;
  constexpr double kMaxWorkWidth = 1920;
  spec.exclude = optional_boxes(probe, "exclude", probe_id);
  const double width =
      optional_positive(probe, "work_width", spec.work_width, probe_id);
  const double features =
      optional_positive(probe, "features", spec.features, probe_id);
  if (width < kMinWorkWidth || width > kMaxWorkWidth ||
      width != std::floor(width) || features != std::floor(features) ||
      features > std::numeric_limits<int>::max()) {
    throw RpcError(kInvalidParams,
                   "work_width must be an integer in 64..1920 and features "
                   "an integer: " +
                       probe_id);
  }
  spec.work_width = static_cast<int>(width);
  spec.features = static_cast<int>(features);
  spec.ratio = optional_positive(probe, "ratio", spec.ratio, probe_id);
  if (spec.ratio >= 1.0) {
    throw RpcError(kInvalidParams, "ratio must be in (0, 1): " + probe_id);
  }
  spec.ransac_px =
      optional_positive(probe, "ransac_px", spec.ransac_px, probe_id);
  spec.min_dt_ms = optional_ms(probe, "min_dt_ms");
}

void decode_keyframe_match(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind,
                      {"references", "exclude", "work_width", "features",
                       "ratio", "ransac_px", "min_dt_ms"});
  spec.keyframe.references = require_hashes(probe, "references", spec.id);
  decode_feature_match(probe, spec.id, spec.keyframe);
}

void decode_camera_place(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(
      probe, spec.id, spec.kind,
      {"maps", "exclude", "focal", "work_width", "features", "contrast",
       "edge", "clahe", "ratio", "ransac_px", "guide_px", "guide_distance",
       "inlier_px", "min_dt_ms"});
  CameraPlaceSpec& place = spec.camera_place;
  place.maps = require_hashes(probe, "maps", spec.id);
  decode_feature_match(probe, spec.id, place);
  require_number(probe, "focal");
  for (const auto& [key, setting] :
       {std::pair{"focal", &place.focal},
        std::pair{"contrast", &place.contrast}, std::pair{"edge", &place.edge},
        std::pair{"clahe", &place.clahe},
        std::pair{"guide_distance", &place.guide_distance},
        std::pair{"inlier_px", &place.inlier_px}}) {
    *setting = optional_positive(probe, key, *setting, spec.id);
  }
  if (probe.get_value("guide_px") == nullptr) {
    return;
  }
  constexpr std::size_t kMaxRounds = 8;
  place.guide_px.clear();
  for (const pa::JsonValue& item : require_array(probe, "guide_px")) {
    place.guide_px.push_back(item.to_double_default(0));
  }
  if (place.guide_px.empty() || place.guide_px.size() > kMaxRounds ||
      !std::all_of(place.guide_px.begin(), place.guide_px.end(),
                   [](double px) { return std::isfinite(px) && px > 0; })) {
    throw RpcError(kInvalidParams,
                   "guide_px needs 1..8 positive numbers: " + spec.id);
  }
}

void decode_ocr(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind, {"invert", "min_dt_ms"});
  if (const pa::JsonValue* invert = probe.get_value("invert")) {
    if (!invert->is_boolean()) {
      throw RpcError(kInvalidParams, "invert must be a boolean: " + spec.id);
    }
    spec.ocr.invert = invert->to_boolean_default();
  }
  spec.ocr.min_dt_ms = optional_ms(probe, "min_dt_ms");
}

// Points [x, y] at `key`, x ascending.
std::vector<cv::Point2d> require_line(const pa::JsonObject& probe,
                                      const char* key,
                                      const std::string& probe_id) {
  std::vector<cv::Point2d> line;
  for (const pa::JsonValue& item : require_array(probe, key)) {
    constexpr double kNone = std::numeric_limits<double>::quiet_NaN();
    const pa::JsonArray* pair = item.to_array();
    const bool ok = pair != nullptr && pair->size() == 2;
    const cv::Point2d point(ok ? (*pair)[0].to_double_default(kNone) : kNone,
                            ok ? (*pair)[1].to_double_default(kNone) : kNone);
    if (!std::isfinite(point.x) || !std::isfinite(point.y) ||
        (!line.empty() && point.x <= line.back().x)) {
      throw RpcError(kInvalidParams,
                     std::string(key) +
                         " needs points [x, y] with x ascending: " + probe_id);
    }
    line.push_back(point);
  }
  if (line.empty()) {
    throw RpcError(kInvalidParams,
                   std::string(key) + " needs a point: " + probe_id);
  }
  return line;
}

void decode_upright_quads(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind,
                      {"line", "above", "below", "first_level", "level_step",
                       "min_height", "min_fit", "scale", "over", "space"});
  constexpr int kMaxLevel = 255;
  UprightQuadsSpec& quads = spec.upright_quads;
  quads.line = require_line(probe, "line", spec.id);
  quads.above = require_number(probe, "above");
  quads.below = require_number(probe, "below");
  quads.first_level = require_int(probe, "first_level");
  quads.level_step = require_int(probe, "level_step");
  quads.min_height = require_number(probe, "min_height");
  quads.min_fit = require_number(probe, "min_fit");
  quads.scale = require_number(probe, "scale");
  if (!(quads.above >= 0) || !(quads.below >= 0) || quads.first_level < 1 ||
      quads.first_level > kMaxLevel || quads.level_step < 1 ||
      quads.level_step > kMaxLevel || !(quads.min_height > 0) ||
      !(quads.min_fit >= 0) || quads.min_fit > 1 || !(quads.scale > 0) ||
      quads.scale > 1) {
    throw RpcError(kInvalidParams,
                   "above and below must be >= 0, first_level and level_step "
                   "in 1..255, min_height > 0, min_fit in [0, 1] and scale in "
                   "(0, 1]: " +
                       spec.id);
  }
  if (probe.get_value("over") != nullptr) {
    quads.over = require_ranges(probe, "over", spec.id);
  }
  quads.over_hsv = optional_hsv(probe, spec.id);
}

cv::Vec3d require_vector(const pa::JsonObject& object, const char* key,
                         const std::string& probe_id) {
  cv::Vec3d vector;
  const pa::JsonArray& items = require_array(object, key);
  bool ok = items.size() == 3;
  for (int i = 0; ok && i < 3; ++i) {
    vector[i] = items[static_cast<std::size_t>(i)].to_double_default(
        std::numeric_limits<double>::quiet_NaN());
    ok = std::isfinite(vector[i]);
  }
  if (!ok) {
    throw RpcError(kInvalidParams,
                   std::string(key) + " needs three numbers: " + probe_id);
  }
  return vector;
}

std::vector<PassingPlane> optional_planes(const pa::JsonObject& probe,
                                          const std::string& probe_id) {
  constexpr std::size_t kMaxPlanes = 8;
  constexpr double kUnitWithin = 0.01;
  std::vector<PassingPlane> planes;
  if (probe.get_value("planes") == nullptr) {
    return planes;
  }
  for (const pa::JsonValue& item : require_array(probe, "planes")) {
    const pa::JsonObject& plane = require_object(item, "planes");
    planes.push_back({require_vector(plane, "up", probe_id),
                      require_vector(plane, "move_per_s", probe_id)});
    if (std::abs(cv::norm(planes.back().up) - 1) > kUnitWithin) {
      throw RpcError(kInvalidParams, "up must be a unit vector: " + probe_id);
    }
  }
  if (planes.size() > kMaxPlanes) {
    throw RpcError(kInvalidParams, "at most 8 planes: " + probe_id);
  }
  return planes;
}

void decode_pixel_shifts(const pa::JsonObject& probe, ProbeSpec& spec) {
  reject_unknown_keys(probe, spec.id, spec.kind,
                      {"work_width", "step", "focal", "planes", "min_dt_ms"});
  constexpr double kMinWorkWidth = 64;
  constexpr double kMaxWorkWidth = 640;
  constexpr double kMinStep = 2;
  constexpr double kMaxStep = 32;
  PixelShiftsProbeSpec& shifts = spec.pixel_shifts;
  const double width =
      optional_positive(probe, "work_width", shifts.work_width, spec.id);
  const double step =
      optional_positive(probe, "step", shifts.shifts.step, spec.id);
  if (width < kMinWorkWidth || width > kMaxWorkWidth ||
      width != std::floor(width) || step < kMinStep || step > kMaxStep ||
      step != std::floor(step)) {
    throw RpcError(kInvalidParams,
                   "work_width must be an integer in 64..640 and step one in "
                   "2..32: " +
                       spec.id);
  }
  if (spec.box.x != 0 || spec.box.y != 0 || spec.box.w != 1 ||
      spec.box.h != 1) {
    throw RpcError(kInvalidParams,
                   "pixel_shifts reads the whole picture: " + spec.id);
  }
  shifts.work_width = static_cast<int>(width);
  shifts.shifts.step = static_cast<int>(step);
  require_number(probe, "focal");
  shifts.shifts.focal =
      optional_positive(probe, "focal", shifts.shifts.focal, spec.id);
  shifts.shifts.planes = optional_planes(probe, spec.id);
  shifts.min_dt_ms = optional_ms(probe, "min_dt_ms");
}

ProbeSpec decode_probe(const pa::JsonObject& probe) {
  ProbeSpec spec;
  spec.id = require_string(probe, "id");
  spec.kind = require_string(probe, "kind");
  const pa::JsonObject& box = require_object(require(probe, "box"), "box");
  spec.box = Box{require_number(box, "x"), require_number(box, "y"),
                 require_number(box, "w"), require_number(box, "h")};
  if (!is_unit_box(spec.box)) {
    throw RpcError(kInvalidParams,
                   "box must lie in 0..1 with w, h > 0: " + spec.id);
  }
  spec.delivery = require_string(probe, "delivery");
  if (spec.delivery != "every" && spec.delivery != "latest") {
    throw RpcError(kInvalidParams,
                   "delivery must be every or latest: " + spec.id);
  }
  if (spec.kind == kTemplateMatchKind) {
    decode_template_match(probe, spec);
  } else if (spec.kind == kTemplateNccKind) {
    decode_template_ncc(probe, spec);
  } else if (spec.kind == kFindKind) {
    decode_find(probe, spec);
  } else if (spec.kind == kLineSharesKind) {
    decode_line_shares(probe, spec);
  } else if (spec.kind == kColorCountKind) {
    decode_color_count(probe, spec);
  } else if (spec.kind == kMotionFlowKind) {
    decode_motion_flow(probe, spec);
  } else if (spec.kind == kGrayPixelsKind) {
    decode_gray_pixels(probe, spec);
  } else if (spec.kind == kKeyframeMatchKind) {
    decode_keyframe_match(probe, spec);
  } else if (spec.kind == kCameraPlaceKind) {
    decode_camera_place(probe, spec);
  } else if (spec.kind == kUprightQuadsKind) {
    decode_upright_quads(probe, spec);
  } else if (spec.kind == kOcrKind) {
    decode_ocr(probe, spec);
  } else if (spec.kind == kPixelShiftsKind) {
    decode_pixel_shifts(probe, spec);
  } else if (spec.kind == kColorStatsKind) {
    reject_unknown_keys(probe, spec.id, spec.kind, {});
  }
  return spec;
}

// `part` of each shift in 1/16 pixels, held within Number's range, as base64 of
// little-endian Numbers.
template <typename Number>
std::string base64_sixteenths(const std::vector<PixelShift>& shifts,
                              float PixelShift::* part) {
  constexpr float kPerPixel = 16;
  constexpr int kByteBits = 8;
  std::string bytes;
  bytes.reserve(shifts.size() * sizeof(Number));
  for (const PixelShift& shift : shifts) {
    const long sixteenths = std::clamp<long>(
        std::lround(shift.*part * kPerPixel),
        std::numeric_limits<Number>::min(), std::numeric_limits<Number>::max());
    for (std::size_t byte = 0; byte < sizeof(Number); ++byte) {
      bytes.push_back(static_cast<char>(sixteenths >> (kByteBits * byte)));
    }
  }
  return encode_base64(bytes);
}

pa::JsonArray rounded_list(const std::vector<double>& values, double scale) {
  pa::JsonArray array;
  for (const double value : values) {
    array.push_back(round_to(value, scale));
  }
  return array;
}

// A blob in game pixels of the picture.
pa::JsonObject blob_json(const FindResult& found, const Blob& blob) {
  constexpr double kPixels = 1e3;
  constexpr double kShares = 1e6;
  pa::JsonObject json;
  json["filter"] = static_cast<std::int64_t>(blob.filter);
  json["x"] = round_to((blob.box.x - found.picture_x) / found.x_scale, kPixels);
  json["y"] = round_to((blob.box.y - found.picture_y) / found.y_scale, kPixels);
  json["w"] = round_to(blob.box.width / found.x_scale, kPixels);
  json["h"] = round_to(blob.box.height / found.y_scale, kPixels);
  json["fill"] =
      round_to(static_cast<double>(blob.area) / blob.box.area(), kShares);
  if (blob.stray) {
    json["stray"] = round_to(*blob.stray, kShares);
  }
  if (blob.score) {
    json["score"] = round_to(*blob.score, kPixels);
  }
  if (blob.overlap) {
    json["overlap"] = round_to(*blob.overlap, kShares);
  }
  if (blob.ground) {
    json["ground"] = round_to(*blob.ground, kShares);
  }
  return json;
}

// A quad in game pixels of the picture.
pa::JsonObject quad_json(const UprightQuad& quad) {
  constexpr double kPixels = 1e3;
  constexpr double kShares = 1e6;
  pa::JsonObject json;
  json["left"] = round_to(quad.left, kPixels);
  json["right"] = round_to(quad.right, kPixels);
  json["top"] = rounded_list({quad.top.begin(), quad.top.end()}, kPixels);
  json["bottom"] =
      rounded_list({quad.bottom.begin(), quad.bottom.end()}, kPixels);
  json["level"] = static_cast<std::int64_t>(quad.level);
  json["fit"] = round_to(quad.fit, kShares);
  if (quad.over) {
    json["over"] = round_to(*quad.over, kShares);
  }
  return json;
}

pa::JsonArray triple(const std::array<double, 3>& values) {
  pa::JsonArray array;
  for (const double value : values) {
    array.push_back(round_to(value, 100));
  }
  return array;
}

// `null` where no camera fits.
pa::JsonValue camera_place_json(const std::optional<CameraPlaceHit>& hit) {
  constexpr double kPlaces = 1e4;
  constexpr double kDegrees = 1e3;
  constexpr double kSpreads = 1e5;
  if (!hit) {
    return pa::JsonValue();
  }
  pa::JsonObject json;
  json["x"] = round_to(hit->x, kPlaces);
  json["y"] = round_to(hit->y, kPlaces);
  json["z"] = round_to(hit->z, kPlaces);
  json["yaw"] = round_to(hit->yaw, kDegrees);
  json["tilt"] = round_to(hit->tilt, kDegrees);
  json["inliers"] = static_cast<std::int64_t>(hit->inliers);
  json["matched"] = static_cast<std::int64_t>(hit->matched);
  json["rival"] = static_cast<std::int64_t>(hit->rival);
  json["roll"] = round_to(hit->roll, kDegrees);
  json["sd"] = rounded_list({hit->sd.begin(), hit->sd.end()}, kSpreads);
  return json;
}

}  // namespace

pa::JsonObject probe_result_json(const ProbeResult& result) {
  pa::JsonObject json;
  std::visit(
      [&json](const auto& value) {
        using T = std::decay_t<decltype(value)>;
        if constexpr (std::is_same_v<T, ColorStats>) {
          json["kind"] = std::string(kColorStatsKind);
          json["mean"] = triple(value.mean);
          json["stddev"] = triple(value.stddev);
        } else if constexpr (std::is_same_v<T, ColorCount>) {
          json["kind"] = std::string(kColorCountKind);
          json["fraction"] = round_to(value.fraction, 1e6);
          json["mean"] =
              value.mean ? pa::JsonValue(triple(*value.mean)) : pa::JsonValue();
        } else if constexpr (std::is_same_v<T, LineShares>) {
          constexpr double kShares = 1e6;
          json["kind"] = std::string(kLineSharesKind);
          json["rows"] = rounded_list(value.rows, kShares);
          json["columns"] = rounded_list(value.columns, kShares);
        } else if constexpr (std::is_same_v<T, FindResult>) {
          json["kind"] = std::string(kFindKind);
          pa::JsonArray blobs;
          for (const Blob& blob : value.blobs) {
            blobs.push_back(blob_json(value, blob));
          }
          json["blobs"] = std::move(blobs);
        } else if constexpr (std::is_same_v<T, GrayPixels>) {
          json["kind"] = std::string(kGrayPixelsKind);
          json["width"] = static_cast<std::int64_t>(value.width);
          json["height"] = static_cast<std::int64_t>(value.height);
          json["pixels"] = encode_base64(value.pixels);
        } else if constexpr (std::is_same_v<T, MotionFlowResult>) {
          constexpr double kFlowScale = 1e5;
          constexpr double kDtScale = 1e3;
          json["kind"] = std::string(kMotionFlowKind);
          json["dx"] = round_to(value.dx, kFlowScale);
          json["dy"] = round_to(value.dy, kFlowScale);
          json["speed"] = round_to(value.speed, kFlowScale);
          json["div"] = round_to(value.div, kFlowScale);
          json["response"] = round_to(value.response, kFlowScale);
          json["coherence"] = round_to(value.coherence, kFlowScale);
          json["dt_ms"] = round_to(value.dt_ms, kDtScale);
          if (value.cells) {
            pa::JsonArray cells;
            for (const MotionFlowCell& cell : *value.cells) {
              pa::JsonObject entry;
              entry["dx"] = round_to(cell.dx, kFlowScale);
              entry["dy"] = round_to(cell.dy, kFlowScale);
              entry["response"] = round_to(cell.response, kFlowScale);
              cells.push_back(std::move(entry));
            }
            json["cells"] = std::move(cells);
          }
        } else if constexpr (std::is_same_v<T, KeyframeMatch>) {
          constexpr double kShiftScale = 1e5;
          constexpr double kScaleScale = 1e4;
          constexpr double kDegreeScale = 1e2;
          json["kind"] = std::string(kKeyframeMatchKind);
          pa::JsonArray hits;
          for (const KeyframeHit& hit : value.hits) {
            pa::JsonObject entry;
            entry["inliers"] = static_cast<std::int64_t>(hit.inliers);
            entry["dx"] = round_to(hit.dx, kShiftScale);
            entry["dy"] = round_to(hit.dy, kShiftScale);
            entry["scale"] = round_to(hit.scale, kScaleScale);
            entry["rot"] = round_to(hit.rot, kDegreeScale);
            hits.push_back(std::move(entry));
          }
          json["hits"] = std::move(hits);
        } else if constexpr (std::is_same_v<T, CameraPlace>) {
          json["kind"] = std::string(kCameraPlaceKind);
          json["seq"] = value.seq;
          json["t_ms"] = round_to(value.t_ms, 10);  // as the frame's
          pa::JsonArray hits;
          for (const std::optional<CameraPlaceHit>& hit : value.hits) {
            hits.push_back(camera_place_json(hit));
          }
          json["hits"] = std::move(hits);
        } else if constexpr (std::is_same_v<T, UprightQuads>) {
          json["kind"] = std::string(kUprightQuadsKind);
          pa::JsonArray quads;
          for (const UprightQuad& quad : value.quads) {
            quads.push_back(quad_json(quad));
          }
          json["quads"] = std::move(quads);
        } else if constexpr (std::is_same_v<T, OcrText>) {
          json["kind"] = std::string(kOcrKind);
          json["seq"] = value.seq;
          json["t_ms"] = round_to(value.t_ms, 10);  // as the frame's
          json["text"] = value.text;
          json["confidence"] = round_to(value.confidence, 1e4);
        } else if constexpr (std::is_same_v<T, PixelShiftsReading>) {
          json["kind"] = std::string(kPixelShiftsKind);
          json["seq"] = value.seq;
          json["t_ms"] = round_to(value.t_ms, 10);  // as the frame's
          json["dt_ms"] = round_to(value.dt_ms, 10);
          json["cols"] = static_cast<std::int64_t>(value.shifts.cols);
          json["rows"] = static_cast<std::int64_t>(value.shifts.rows);
          const std::vector<PixelShift>& shifts = value.shifts.shifts;
          json["dx"] = base64_sixteenths<std::int16_t>(shifts, &PixelShift::dx);
          json["dy"] = base64_sixteenths<std::int16_t>(shifts, &PixelShift::dy);
          json["miss"] =
              base64_sixteenths<std::uint8_t>(shifts, &PixelShift::miss);
        } else if constexpr (std::is_same_v<T, TemplateNcc>) {
          json["kind"] = std::string(kTemplateNccKind);
          json["score"] = round_to(value.score, 1e6);
          json["x"] = round_to(value.x, 1e5);
          json["y"] = round_to(value.y, 1e5);
        } else {
          json["kind"] = std::string(kTemplateMatchKind);
          json["score"] = round_to(value.score, 1e6);
          json["x"] = round_to(value.x, 1e5);
          json["y"] = round_to(value.y, 1e5);
        }
      },
      result);
  return json;
}

pa::JsonValue parse_message(const std::string& line) {
  pa::JsonValue value = pa::parse_json(line);
  if (value.is_null()) {
    // CoreLib's parser returns null for malformed text.
    throw RpcError(kParseError, "parse error");
  }
  return value;
}

Request decode_request(const pa::JsonValue& message) {
  const pa::JsonObject* object = message.to_object();
  if (object == nullptr) {
    throw RpcError(kInvalidRequest, "request must be an object");
  }
  Request request;
  if (const pa::JsonValue* id = object->get_value("id")) {
    request.id = id->clone();
    request.has_id = true;
  }
  const std::string* version = object->get_string("jsonrpc");
  const std::string* method = object->get_string("method");
  if (version == nullptr || *version != "2.0" || method == nullptr) {
    throw RpcError(kInvalidRequest, "invalid request");
  }
  request.method = *method;
  if (const pa::JsonValue* params = object->get_value("params")) {
    const pa::JsonObject* params_object = params->to_object();
    if (params_object == nullptr) {
      throw RpcError(kInvalidParams, "params must be an object");
    }
    request.params = params_object->clone();
  }
  return request;
}

HelloParams decode_hello(const pa::JsonObject& params) {
  HelloParams hello;
  const pa::JsonValue& protocol = require(params, "protocol");
  if (!protocol.is_integer()) {
    throw RpcError(kInvalidParams, "param must be an integer: protocol");
  }
  hello.protocol = protocol.to_integer_default();
  hello.client = require_string(params, "client");
  if (const pa::JsonValue* run = params.get_value("run")) {
    const pa::JsonObject* object = run->to_object();
    if (object == nullptr) {
      throw RpcError(kInvalidParams, "param must be an object: run");
    }
    HelloRun scope{require_string(*object, "folder"),
                   require_string(*object, "checkpoint"),
                   require_string(*object, "record")};
    if (scope.record != "frames" && scope.record != "none" &&
        scope.record != "on_input") {
      throw RpcError(kInvalidParams,
                     "run.record must be frames, none or on_input");
    }
    hello.run = std::move(scope);
  }
  return hello;
}

LoadStateParams decode_load_state(const pa::JsonObject& params) {
  return LoadStateParams{require_string(params, "path")};
}

SaveParams decode_save(const pa::JsonObject& params) {
  return SaveParams{require_string(params, "path")};
}

UploadTemplateParams decode_upload_template(const pa::JsonObject& params) {
  return UploadTemplateParams{require_base64(params, "png")};
}

UploadPointMapParams decode_upload_point_map(const pa::JsonObject& params) {
  return UploadPointMapParams{require_base64(params, "points"),
                              require_base64(params, "descriptors")};
}

SubscribeParams decode_subscribe(const pa::JsonObject& params) {
  SubscribeParams subscribe;
  for (const pa::JsonValue& item : require_array(params, "probes")) {
    subscribe.probes.push_back(decode_probe(require_object(item, "probe")));
  }
  return subscribe;
}

UnsubscribeParams decode_unsubscribe(const pa::JsonObject& params) {
  UnsubscribeParams unsubscribe;
  for (const pa::JsonValue& item : require_array(params, "ids")) {
    const std::string* id = item.to_string();
    if (id == nullptr) {
      throw RpcError(kInvalidParams, "ids must be strings");
    }
    unsubscribe.ids.push_back(*id);
  }
  return unsubscribe;
}

namespace {

// The buttons by KeyMask bit (backend.h).
constexpr std::array<const char*, 19> kButtons = {
    "A",    "B",    "Select", "Start",  "Right", "Left", "Up",
    "Down", "R",    "L",      "Home",   "X",     "Y",    "ZL",
    "ZR",   "Plus", "Minus",  "LStick", "RStick"};

}  // namespace

KeyMask button_mask(const std::string& name) {
  for (std::size_t bit = 0; bit < kButtons.size(); bit++) {
    if (name == kButtons[bit]) {
      return static_cast<KeyMask>(1u << bit);
    }
  }
  return 0;
}

std::string button_names(KeyMask mask) {
  std::string out;
  for (std::size_t bit = 0; bit < kButtons.size(); bit++) {
    if ((mask & (1u << bit)) != 0) {
      if (!out.empty()) {
        out += ',';
      }
      out += kButtons[bit];
    }
  }
  return out;
}

RpcError switch_button_refusal(const std::string& backend, KeyMask mask) {
  std::string button;
  for (std::size_t bit = 0; bit < kButtons.size(); bit++) {
    if ((mask & kSwitchOnlyKeys & (1u << bit)) != 0) {
      button = kButtons[bit];
      break;
    }
  }
  pa::JsonObject data;
  data["backend"] = backend;
  data["button"] = button;
  return RpcError(kInvalidParams,
                  button + " is a Switch button: the " + backend +
                      " backend has no " + button,
                  std::move(data));
}

RpcError switch_stick_refusal(const std::string& backend,
                              const std::string& stick) {
  pa::JsonObject data;
  data["backend"] = backend;
  data["stick"] = stick;
  return RpcError(
      kInvalidParams,
      stick + " is a Switch stick: the " + backend + " backend has no sticks",
      std::move(data));
}

SubmitParams decode_submit(const pa::JsonObject& params) {
  SubmitParams submit;
  submit.batch_id = require_string(params, "batch_id");
  if (params.get_value("start_at_t_ms") != nullptr) {
    submit.start_at_t_ms = optional_ms(params, "start_at_t_ms");
  }
  for (const pa::JsonValue& item : require_array(params, "commands")) {
    const pa::JsonObject& command = require_object(item, "command");
    InputCommand input;
    if (command.get_value("press") != nullptr) {
      for (const pa::JsonValue& button : require_array(command, "press")) {
        const std::string* name = button.to_string();
        const KeyMask bit = name == nullptr ? KeyMask{0} : button_mask(*name);
        if (bit == 0) {
          throw RpcError(kInvalidParams, "unknown button in press");
        }
        input.buttons = static_cast<KeyMask>(input.buttons | bit);
      }
      input.left_stick = optional_stick(command, "left_stick");
      input.right_stick = optional_stick(command, "right_stick");
      input.hold_ms = optional_ms(command, "hold_ms");
      input.cooldown_ms = optional_ms(command, "cooldown_ms");
    } else if (command.get_value("wait_ms") != nullptr) {
      input.is_wait = true;
      input.wait_ms = optional_ms(command, "wait_ms");
    } else {
      throw RpcError(kInvalidParams, "command needs press or wait_ms");
    }
    submit.commands.push_back(input);
  }
  return submit;
}

CancelParams decode_cancel(const pa::JsonObject& params) {
  CancelParams cancel;
  if (params.get_value("then") != nullptr) {
    cancel.then =
        decode_submit(require_object(*params.get_value("then"), "then"));
  }
  return cancel;
}

void decode_reset(const pa::JsonObject&) {}

LeaseAcquireParams decode_lease_acquire(const pa::JsonObject& params) {
  LeaseAcquireParams lease;
  lease.owner = require_string(params, "owner");
  if (lease.owner.empty()) {
    throw RpcError(kInvalidParams, "owner must not be empty");
  }
  if (params.get_value("ttl_ms") != nullptr) {
    lease.ttl_ms = require_number(params, "ttl_ms");
    if (!(lease.ttl_ms > 0)) {
      throw RpcError(kInvalidParams, "ttl_ms must be positive");
    }
  }
  if (const pa::JsonValue* take = params.get_value("take_over")) {
    if (!take->is_boolean()) {
      throw RpcError(kInvalidParams, "take_over must be a boolean");
    }
    lease.take_over = take->to_boolean_default();
  }
  return lease;
}

KeepAwakeSetParams decode_keepawake_set(const pa::JsonObject& params) {
  KeepAwakeSetParams set;
  set.seconds = require_int(params, "seconds");
  if (set.seconds < 0 || set.seconds > kMaxKeepAwakeS) {
    throw RpcError(kInvalidParams,
                   "seconds must be 0.." + std::to_string(kMaxKeepAwakeS));
  }
  set.key = require_string(params, "key");
  if (!keep_awake_key(set.key)) {
    throw RpcError(kInvalidParams, "not a keep-awake key: " + set.key);
  }
  return set;
}

ViewportSetParams decode_viewport_set(const pa::JsonObject& params) {
  return ViewportSetParams{require_string(params, "viewport")};
}

pa::JsonValue result_message(const pa::JsonValue& id, pa::JsonObject result) {
  pa::JsonObject message;
  message["jsonrpc"] = "2.0";
  message["id"] = id.clone();
  message["result"] = std::move(result);
  return message;
}

pa::JsonValue error_message(const pa::JsonValue& id, const RpcError& error) {
  pa::JsonObject body;
  body["code"] = static_cast<std::int64_t>(error.code());
  body["message"] = std::string(error.what());
  if (!error.data().is_null()) {
    body["data"] = error.data().clone();
  }
  pa::JsonObject message;
  message["jsonrpc"] = "2.0";
  message["id"] = id.clone();
  message["error"] = std::move(body);
  return message;
}

namespace {

// `viewport` and `game_size`, as hello's backend and viewport.set give them.
void add_picture(pa::JsonObject& object, const Viewport& picture_in_frame) {
  const Box& picture = picture_in_frame.picture;
  pa::JsonObject viewport;
  viewport["x"] = picture.x;
  viewport["y"] = picture.y;
  viewport["w"] = picture.w;
  viewport["h"] = picture.h;
  object["viewport"] = std::move(viewport);
  pa::JsonObject game_size;
  game_size["width"] = static_cast<std::int64_t>(picture_in_frame.game_width);
  game_size["height"] =
      static_cast<std::int64_t>(picture_in_frame.game_height);
  object["game_size"] = std::move(game_size);
}

}  // namespace

pa::JsonObject viewport_set_result(const Viewport& viewport) {
  pa::JsonObject result;
  add_picture(result, viewport);
  return result;
}

RpcError run_attached_refusal(int conn) {
  return RpcError(kInvalidParams,
                  "a run is attached on connection " + std::to_string(conn));
}

pa::JsonObject hello_result(const BackendInfo& backend) {
  pa::JsonObject info;
  info["kind"] = backend.kind;
  info["game_code"] = backend.game_code;
  info["frame_rate"] = backend.frame_rate;
  info["width"] = static_cast<std::int64_t>(backend.width);
  info["height"] = static_cast<std::int64_t>(backend.height);
  add_picture(info, backend.viewport);
  pa::JsonArray kinds;
  for (const std::string& kind : probe_kinds()) {
    kinds.push_back(kind);
  }
  pa::JsonObject result;
  result["protocol"] = kProtocolVersion;
  result["daemon"] = kDaemonName;
  result["backend"] = std::move(info);
  result["probe_kinds"] = std::move(kinds);
  // Notes a program sends only to a daemon that lists them: one from before
  // the note answers it with an error, which would end the run.
  pa::JsonArray notes;
  notes.push_back(std::string("boxes"));
  result["watch_notes"] = std::move(notes);
  return result;
}

pa::JsonObject load_state_result(std::int64_t seq, std::int64_t load) {
  pa::JsonObject result;
  result["seq"] = seq;
  result["load"] = load;
  return result;
}

pa::JsonObject save_result(std::int64_t seq) {
  pa::JsonObject result;
  result["seq"] = seq;
  return result;
}

pa::JsonObject upload_template_result(const std::string& hash) {
  pa::JsonObject result;
  result["template"] = hash;
  return result;
}

pa::JsonObject upload_point_map_result(const std::string& hash) {
  pa::JsonObject result;
  result["map"] = hash;
  return result;
}

pa::JsonObject subscribe_result(const std::vector<std::string>& ids) {
  pa::JsonArray list;
  for (const std::string& id : ids) {
    list.push_back(id);
  }
  pa::JsonObject result;
  result["subscribed"] = std::move(list);
  return result;
}

pa::JsonObject unsubscribe_result(const std::vector<std::string>& ids) {
  pa::JsonArray list;
  for (const std::string& id : ids) {
    list.push_back(id);
  }
  pa::JsonObject result;
  result["unsubscribed"] = std::move(list);
  return result;
}

pa::JsonObject submit_result(const std::string& batch_id,
                             std::int64_t start_seq) {
  pa::JsonObject result;
  result["batch_id"] = batch_id;
  result["start_seq"] = start_seq;
  return result;
}

pa::JsonObject cancel_result(std::int64_t released_seq) {
  pa::JsonObject result;
  result["released_seq"] = released_seq;
  return result;
}

pa::JsonObject probe_results_json(
    const std::vector<std::pair<std::string, ProbeResult>>& results) {
  pa::JsonObject probes;
  for (const auto& [id, result] : results) {
    probes[id] = probe_result_json(result);
  }
  return probes;
}

pa::JsonValue frame_notification(std::int64_t seq, std::int64_t load,
                                 double t_ms, pa::JsonObject probes) {
  pa::JsonObject params;
  params["seq"] = seq;
  params["load"] = load;
  params["t_ms"] = round_to(t_ms, 10);
  params["probes"] = std::move(probes);
  pa::JsonObject message;
  message["jsonrpc"] = "2.0";
  message["method"] = "frame";
  message["params"] = std::move(params);
  return message;
}

pa::JsonValue gap_notification(std::int64_t from_seq, std::int64_t to_seq,
                               double from_t_ms, double to_t_ms) {
  pa::JsonObject params;
  params["from_seq"] = from_seq;
  params["to_seq"] = to_seq;
  params["from_t_ms"] = round_to(from_t_ms, 10);
  params["to_t_ms"] = round_to(to_t_ms, 10);
  pa::JsonObject message;
  message["jsonrpc"] = "2.0";
  message["method"] = "gap";
  message["params"] = std::move(params);
  return message;
}

pa::JsonObject status_result(const DaemonStatus& status) {
  pa::JsonObject result;
  result["t_ms"] = round_to(status.t_ms, 10);
  result["backend"] = status.backend;
  if (status.client) {
    result["client"] = *status.client;
  } else {
    result["client"] = pa::JsonValue();
  }
  result["clients"] = status.clients;
  if (status.lease) {
    result["lease"] = lease_json(*status.lease, status.t_ms);
  } else {
    result["lease"] = pa::JsonValue();
  }
  result["fidelity"] = status.fidelity;
  pa::JsonArray threads;
  for (const ThreadBeat& beat : status.health.threads) {
    pa::JsonObject thread;
    thread["name"] = beat.name;
    thread["seq"] = beat.seq;
    thread["t_ms"] = round_to(beat.t_ms, 10);
    threads.push_back(std::move(thread));
  }
  result["threads"] = std::move(threads);
  pa::JsonObject ring;
  ring["depth"] = static_cast<std::int64_t>(status.health.ring_depth);
  ring["capacity"] = static_cast<std::int64_t>(status.health.ring_capacity);
  result["ring"] = std::move(ring);
  pa::JsonObject gaps;
  gaps["count"] = status.health.gaps;
  gaps["frames"] = status.health.gap_frames;
  result["gaps"] = std::move(gaps);
  return result;
}

pa::JsonObject lease_json(const LeaseHolder& holder, double now_ms) {
  pa::JsonObject lease;
  lease["owner"] = holder.owner;
  lease["client"] = holder.client;
  lease["held_ms"] = static_cast<std::int64_t>(now_ms - holder.since_ms);
  lease["ttl_ms"] = static_cast<std::int64_t>(holder.ttl_ms);
  return lease;
}

pa::JsonObject lease_acquire_result(const LeaseHolder& holder, double now_ms) {
  pa::JsonObject result;
  result["lease"] = lease_json(holder, now_ms);
  return result;
}

pa::JsonObject lease_release_result(bool released) {
  pa::JsonObject result;
  result["released"] = released;
  return result;
}

RpcError lease_refusal(const LeaseHolder& holder, double now_ms) {
  return RpcError(kLeaseHeld, "input lease held by " + holder.owner,
                  lease_json(holder, now_ms));
}

RpcError view_only_refusal(const std::string& backend,
                           const std::string& method) {
  pa::JsonObject data;
  data["backend"] = backend;
  data["method"] = method;
  return RpcError(kBackendError,
                  "the " + backend + " backend is view-only: it takes no input",
                  std::move(data));
}

pa::JsonValue batch_done_notification(const std::string& batch_id,
                                      std::int64_t seq, double t_ms) {
  pa::JsonObject params;
  params["batch_id"] = batch_id;
  params["seq"] = seq;
  params["t_ms"] = round_to(t_ms, 10);
  pa::JsonObject message;
  message["jsonrpc"] = "2.0";
  message["method"] = "batch_done";
  message["params"] = std::move(params);
  return message;
}

pa::JsonObject shutdown_result() {
  pa::JsonObject result;
  result["shutting_down"] = true;
  return result;
}

pa::JsonObject keepawake_set_result(long seconds, const std::string& key) {
  pa::JsonObject result;
  result["seconds"] = static_cast<std::int64_t>(seconds);
  result["key"] = key;
  return result;
}

pa::JsonValue stop_notification(const std::string& reason) {
  pa::JsonObject params;
  params["reason"] = reason;
  pa::JsonObject message;
  message["jsonrpc"] = "2.0";
  message["method"] = "stop";
  message["params"] = std::move(params);
  return message;
}

pa::JsonValue keepawake_notification(const std::string& key, double idle_ms) {
  pa::JsonObject params;
  params["key"] = key;
  params["idle_ms"] = static_cast<std::int64_t>(idle_ms);
  pa::JsonObject message;
  message["jsonrpc"] = "2.0";
  message["method"] = "keepawake";
  message["params"] = std::move(params);
  return message;
}

pa::JsonValue wire_log_line(const char* dir, double t_ms, pa::JsonValue msg,
                            std::optional<int> conn,
                            const std::optional<std::string>& owner) {
  pa::JsonObject line;
  line["dir"] = dir;
  line["t_ms"] = round_to(t_ms, 10);
  if (conn) {
    line["conn"] = static_cast<std::int64_t>(*conn);
  }
  if (owner) {
    line["owner"] = *owner;
  }
  line["msg"] = std::move(msg);
  return line;
}

std::string to_line(const pa::JsonValue& value) { return value.dump(-1); }

}  // namespace gamepilot
