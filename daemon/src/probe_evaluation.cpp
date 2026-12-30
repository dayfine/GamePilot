#include "probe_evaluation.h"

#include <algorithm>
#include <cmath>
#include <exception>
#include <memory>
#include <opencv2/imgproc.hpp>
#include <string>
#include <utility>
#include <vector>

#include "camera_place.h"
#include "work_picture.h"

namespace gamepilot {

namespace {

// The uploaded PNG with alpha for `hash`; an empty Mat for no hash.
cv::Mat find_template(const TemplateStore& templates, const std::string& hash) {
  if (hash.empty()) {
    return cv::Mat();
  }
  const cv::Mat* image = templates.find_with_alpha(hash);
  if (image == nullptr) {
    throw RpcError(kInvalidParams, "unknown template: " + hash);
  }
  return *image;
}

// core.find@1 onto a width x height frame: its game pixels are the viewport's
// frame pixels per game pixel on each axis. Its template and shape are not
// scaled: a template is compared at its own size, as the fork's
// ExactImageMatcher scales the blob to it, and a shape is sampled at the blob.
FrameFind map_find_probe(const FindSpec& spec, const TemplateStore& templates,
                         const Viewport& viewport, int width, int height) {
  const double x_scale = viewport.picture.w * width / viewport.game_width;
  const double y_scale = viewport.picture.h * height / viewport.game_height;
  return map_find(spec, x_scale, y_scale,
                  find_template(templates, spec.template_hash),
                  find_template(templates, spec.shape_hash));
}

SlowProbe<CameraPlace> map_camera_place(const ProbeSpec& probe,
                                        const PointMapStore& point_maps,
                                        const cv::Rect& picture) {
  std::vector<PointMap> maps;
  for (const std::string& hash : probe.camera_place.maps) {
    const PointMap* map = point_maps.find(hash);
    if (map == nullptr) {
      throw RpcError(kInvalidParams, "unknown point map: " + hash);
    }
    maps.push_back(*map);
  }
  const auto reader = std::make_shared<const CameraPlaceReader>(
      probe.camera_place, probe.box,
      static_cast<double>(picture.width) / picture.height, std::move(maps));
  return SlowProbe<CameraPlace>(
      [reader](const cv::Mat& shown) {
        return CameraPlace{0, 0, reader->read(shown)};
      },
      probe.camera_place.min_dt_ms);
}

SlowProbe<OcrText> map_ocr(const OcrSpec& spec,
                           const OcrModelFolder& ocr_model) {
  std::shared_ptr<const OcrModel> model;
  try {
    model = ocr_model.model();
  } catch (const std::exception& error) {
    throw RpcError(kInvalidParams, error.what());
  }
  return SlowProbe<OcrText>(
      [model, invert = spec.invert](const cv::Mat& line) {
        return model->read(line, invert);
      },
      spec.min_dt_ms);
}

PixelShiftsProbe map_pixel_shifts(const ProbeSpec& probe,
                                  const cv::Rect& picture) {
  constexpr int kSmallestSide = 12;  // pixel_shifts' own
  // The grid's first row must lie in the picture.
  const int min_height =
      std::max(kSmallestSide, probe.pixel_shifts.shifts.step / 2 + 1);
  const cv::Size work =
      work_size_of(probe.pixel_shifts.work_width,
                   static_cast<double>(picture.width) / picture.height);
  if (work.height < min_height) {
    throw RpcError(kInvalidParams, "pixel_shifts work picture is under " +
                                       std::to_string(min_height) +
                                       " pixels high: " + probe.id);
  }
  return PixelShiftsProbe(probe.pixel_shifts, work);
}

template <typename Reading>
std::optional<ProbeResult> as_result(std::optional<Reading> reading) {
  return reading ? std::optional<ProbeResult>(std::move(*reading))
                 : std::nullopt;
}

// The size in game pixels of `pixels`, a rectangle of a width x height frame:
// its frame pixels over the frame pixels per game pixel, rounded, at least 1.
cv::Size game_size_of(const cv::Rect& pixels, const Viewport& viewport,
                      int width, int height) {
  const double x_scale = viewport.picture.w * width / viewport.game_width;
  const double y_scale = viewport.picture.h * height / viewport.game_height;
  const auto unscaled = [](int size, double scale) {
    return std::max(1, static_cast<int>(std::lround(size / scale)));
  };
  return cv::Size(unscaled(pixels.width, x_scale),
                  unscaled(pixels.height, y_scale));
}

}  // namespace

FrameProbe map_probe(const ProbeSpec& probe, const TemplateStore& templates,
                     const Viewport& viewport, int width, int height,
                     const PointMapStore& point_maps,
                     const OcrModelFolder& ocr_model) {
  if (!is_known_probe_kind(probe.kind)) {
    pa::JsonObject data;
    data["kind"] = probe.kind;
    throw RpcError(kUnknownProbeKind, "unknown probe kind", std::move(data));
  }
  FrameProbe mapped;
  mapped.spec = probe;
  mapped.viewport = viewport;
  mapped.frame_width = width;
  mapped.frame_height = height;
  mapped.pixels =
      box_to_pixels(picture_box_to_frame(viewport, probe.box), width, height);
  if (probe.kind == kFindKind && probe.find) {
    mapped.find =
        map_find_probe(*probe.find, templates, viewport, width, height);
    return mapped;
  }
  if (probe.kind == kGrayPixelsKind) {
    const cv::Size game = game_size_of(mapped.pixels, viewport, width, height);
    const auto scaled = [&probe](int side) {
      return std::max(
          1, static_cast<int>(std::lround(side * probe.pixels_scale)));
    };
    mapped.game_size = cv::Size(scaled(game.width), scaled(game.height));
    return mapped;
  }
  if (probe.kind == kKeyframeMatchKind) {
    std::vector<cv::Mat> references;
    for (const std::string& hash : probe.keyframe.references) {
      const cv::Mat* image = templates.find(hash);
      if (image == nullptr) {
        throw RpcError(kInvalidParams, "unknown template: " + hash);
      }
      references.push_back(*image);
    }
    mapped.picture = box_to_pixels(viewport.picture, width, height);
    mapped.keyframe = make_keyframe_state(
        probe.keyframe, probe.box,
        static_cast<double>(mapped.picture.width) / mapped.picture.height,
        references);
    return mapped;
  }
  if (probe.kind == kCameraPlaceKind) {
    mapped.picture = box_to_pixels(viewport.picture, width, height);
    mapped.camera_place.emplace(
        map_camera_place(probe, point_maps, mapped.picture));
    return mapped;
  }
  if (probe.kind == kOcrKind) {
    mapped.ocr.emplace(map_ocr(probe.ocr, ocr_model));
    return mapped;
  }
  if (probe.kind == kPixelShiftsKind) {
    mapped.picture = box_to_pixels(viewport.picture, width, height);
    mapped.pixel_shifts.emplace(map_pixel_shifts(probe, mapped.picture));
    return mapped;
  }
  if (probe.kind == kUprightQuadsKind) {
    mapped.picture = box_to_pixels(viewport.picture, width, height);
    return mapped;
  }
  if (probe.kind == kMotionFlowKind) {
    constexpr int kMinCellPx = 16;
    const MotionFlowSpec& mf = probe.motion_flow;
    const int scaled_w =
        static_cast<int>(std::lround(mapped.pixels.width * mf.scale));
    const int scaled_h =
        static_cast<int>(std::lround(mapped.pixels.height * mf.scale));
    const int cell_w = scaled_w / mf.grid.cols;
    const int cell_h = scaled_h / mf.grid.rows;
    if (cell_w < kMinCellPx || cell_h < kMinCellPx) {
      throw RpcError(kInvalidParams,
                     "motion_flow cell is smaller than 16x16: " + probe.id);
    }
    MotionFlowState state;
    state.scaled_size = cv::Size(scaled_w, scaled_h);
    state.cell_size = cv::Size(cell_w, cell_h);
    state.picture_w_px = viewport.picture.w * width;
    state.picture_h_px = viewport.picture.h * height;
    cv::createHanningWindow(state.hann, state.cell_size, CV_32F);
    mapped.motion_flow = std::move(state);
    return mapped;
  }
  if (probe.kind != kTemplateMatchKind && probe.kind != kTemplateNccKind) {
    return mapped;
  }
  const cv::Mat* image = templates.find(probe.template_hash);
  if (image == nullptr) {
    throw RpcError(kInvalidParams, "unknown template: " + probe.template_hash);
  }
  cv::Mat game_pixels;
  if (probe.kind == kTemplateNccKind) {
    cv::cvtColor(*image, game_pixels, cv::COLOR_BGR2GRAY);
  } else {
    // A mask is made in game pixels, where the drawn colors are exact, and
    // scaled after: a seam pixel then blends the masks, not the colors.
    game_pixels = probe.ink ? ink_mask(*image, *probe.ink) : *image;
  }
  cv::Size size =
      template_size_in_frame(viewport, image->size(), width, height);
  if (probe.kind == kTemplateNccKind && probe.template_scale != 1.0) {
    const auto scaled = [&probe](int side) {
      return std::max(
          1, static_cast<int>(std::lround(side * probe.template_scale)));
    };
    size = cv::Size(scaled(size.width), scaled(size.height));
  }
  mapped.template_image = scale_template(game_pixels, size);
  if (mapped.template_image.cols > mapped.pixels.width ||
      mapped.template_image.rows > mapped.pixels.height) {
    throw RpcError(kInvalidParams,
                   "box is smaller than the template: " + probe.id);
  }
  if (probe.skip_seams) {
    mapped.compared = whole_pixels(mapped.template_image);
    if (cv::countNonZero(mapped.compared) == 0) {
      throw RpcError(kInvalidParams,
                     "the scaled template has no whole pixel: " + probe.id);
    }
  }
  return mapped;
}

bool ensure_probe_mapped(FrameProbe& probe, const TemplateStore& templates,
                         const Viewport& viewport, const cv::Mat& frame,
                         const PointMapStore& point_maps,
                         const OcrModelFolder& ocr_model) {
  if (frame.cols <= 0 || frame.rows <= 0) {
    return false;
  }
  if (probe.frame_width == frame.cols && probe.frame_height == frame.rows) {
    return true;
  }
  try {
    probe = map_probe(probe.spec, templates, viewport, frame.cols, frame.rows,
                      point_maps, ocr_model);
    return true;
  } catch (const RpcError&) {
    return false;
  }
}

void reset_probe_state(FrameProbe& probe) {
  if (probe.motion_flow) {
    probe.motion_flow->reset();
  }
  if (probe.keyframe) {
    probe.keyframe->prev_t_ms.reset();
  }
  if (probe.camera_place) {
    probe.camera_place->reset();
  }
  if (probe.ocr) {
    probe.ocr->reset();
  }
  if (probe.pixel_shifts) {
    probe.pixel_shifts->reset();
  }
}

std::optional<ProbeResult> evaluate_probe(FrameProbe& probe,
                                          const cv::Mat& frame, double t_ms) {
  if (probe.spec.kind == kMotionFlowKind && probe.motion_flow) {
    std::optional<MotionFlowResult> flow =
        motion_flow(frame, probe.pixels, probe.spec.motion_flow,
                    *probe.motion_flow, t_ms);
    if (!flow) {
      return std::nullopt;
    }
    return ProbeResult(std::move(*flow));
  }
  if (probe.spec.kind == kKeyframeMatchKind && probe.keyframe) {
    std::optional<KeyframeMatch> match = keyframe_match(
        frame, probe.picture, probe.spec.keyframe, *probe.keyframe, t_ms);
    if (!match) {
      return std::nullopt;
    }
    return ProbeResult(std::move(*match));
  }
  if (probe.camera_place) {
    return as_result(probe.camera_place->read_now(frame(probe.picture), t_ms));
  }
  if (probe.pixel_shifts) {
    return as_result(probe.pixel_shifts->read_now(frame(probe.picture), t_ms));
  }
  if (probe.ocr) {
    return as_result(probe.ocr->read_now(frame(probe.pixels), t_ms));
  }
  if (probe.spec.kind == kTemplateMatchKind) {
    TemplateMatch match =
        probe.spec.ink
            ? mask_match(frame, probe.template_image, probe.pixels,
                         *probe.spec.ink, probe.compared)
            : template_match(frame, probe.template_image, probe.pixels);
    match.x = frame_x_to_picture(probe.viewport, match.x / frame.cols);
    match.y = frame_y_to_picture(probe.viewport, match.y / frame.rows);
    return match;
  }
  if (probe.spec.kind == kTemplateNccKind) {
    TemplateNcc match =
        template_ncc(frame, probe.template_image, probe.pixels);
    match.x = frame_x_to_picture(probe.viewport, match.x / frame.cols);
    match.y = frame_y_to_picture(probe.viewport, match.y / frame.rows);
    return match;
  }
  if (probe.spec.kind == kFindKind) {
    FindResult found = find_blobs(frame, probe.pixels, probe.find);
    found.picture_x = probe.viewport.picture.x * frame.cols;
    found.picture_y = probe.viewport.picture.y * frame.rows;
    return found;
  }
  if (probe.spec.kind == kUprightQuadsKind) {
    const cv::Size game(probe.viewport.game_width, probe.viewport.game_height);
    return upright_quads(frame(probe.picture), game,
                         box_to_pixels(probe.spec.box, game.width, game.height),
                         probe.spec.upright_quads);
  }
  if (probe.spec.kind == kGrayPixelsKind) {
    return gray_pixels(frame, probe.pixels, probe.game_size);
  }
  if (probe.spec.kind == kLineSharesKind) {
    return line_shares(frame, probe.pixels, probe.spec.pixel_test);
  }
  if (probe.spec.kind == kColorCountKind) {
    return color_count(frame, probe.pixels, probe.spec.color_range);
  }
  return color_stats(frame, probe.pixels);
}

std::optional<ProbeResult> exchange_probe(FrameProbe& probe,
                                          const cv::Mat& frame,
                                          std::int64_t seq, double t_ms,
                                          ReadThread& thread) {
  if (probe.camera_place) {
    return as_result(
        probe.camera_place->exchange(frame(probe.picture), seq, t_ms, thread));
  }
  if (probe.pixel_shifts) {
    return as_result(
        probe.pixel_shifts->exchange(frame(probe.picture), seq, t_ms, thread));
  }
  if (probe.ocr) {
    return as_result(
        probe.ocr->exchange(frame(probe.pixels), seq, t_ms, thread));
  }
  return evaluate_probe(probe, frame, t_ms);
}

}  // namespace gamepilot
