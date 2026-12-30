// Subscribed probes mapped onto frames: the checks subscribe makes, the box and
// template in frame pixels, and the evaluation of each probe. Shared by the
// daemon's frame loop and the offline probe_images tool.

#pragma once

#include <opencv2/core.hpp>
#include <optional>

#include "ocr.h"
#include "pixel_shifts_probe.h"
#include "point_map_store.h"
#include "probes.h"
#include "rpc.h"
#include "slow_probe.h"
#include "template_store.h"
#include "viewport.h"

namespace gamepilot {

// A subscribed probe on frames of one size.
struct FrameProbe {
  ProbeSpec spec;
  Viewport viewport;
  int frame_width = 0;   // frame dimensions this probe was mapped against
  int frame_height = 0;
  cv::Rect pixels;  // the box in frame pixels
  // core.keyframe_match@1, core.camera_place@1, core.upright_quads@1 and
  // core.pixel_shifts@1 only: the game picture in frame pixels.
  cv::Rect picture;
  // core.template_match@1 (BGR, or with ink its mask) and core.template_ncc@1
  // (8-bit grayscale): the template scaled to frame pixels, and for
  // core.template_ncc@1 then by its scale.
  cv::Mat template_image;
  // core.template_match@1 with skip_seams only: the template's whole pixels
  // (whole_pixels), the ones compared.
  cv::Mat compared;
  // core.find@1 only: its params in frame pixels, with its template and shape.
  FrameFind find;
  // core.gray_pixels@1 only: the box's size in game pixels, times its
  // pixels_scale.
  cv::Size game_size;
  // core.motion_flow@1 only: per-probe temporal state (previous grayscale ROI,
  // timestamp, and precomputed Hann window).
  std::optional<MotionFlowState> motion_flow;
  // core.keyframe_match@1 only: its work mask and its references' features.
  std::optional<KeyframeState> keyframe;
  // core.camera_place@1 only.
  std::optional<SlowProbe<CameraPlace>> camera_place;
  // core.ocr@1 only.
  std::optional<SlowProbe<OcrText>> ocr;
  // core.pixel_shifts@1 only.
  std::optional<PixelShiftsProbe> pixel_shifts;
};

// Maps the probe's picture-relative box (and template, given in game pixels)
// onto a width x height frame. Throws RpcError kUnknownProbeKind for an
// unknown kind, and kInvalidParams for a template_match probe whose template
// is not in `templates` or, scaled, does not fit its box (or, with skip_seams,
// has no whole pixel), for a find probe whose template or shape is not in
// `templates`, and for a motion_flow probe whose scaled grid cell is smaller
// than 16x16 pixels, for a keyframe_match probe whose reference is not in
// `templates`, for a camera_place probe whose map is not in `point_maps`,
// for an ocr probe when `ocr_model` has no model, and for a pixel_shifts probe
// whose work picture is under 12 pixels high.
FrameProbe map_probe(const ProbeSpec& probe, const TemplateStore& templates,
                     const Viewport& viewport, int width, int height,
                     const PointMapStore& point_maps = {},
                     const OcrModelFolder& ocr_model = {});

// Remaps `probe` when `frame` dimensions differ from what it was mapped for
// (e.g. ViewBackend --crop auto or window resize). Returns false if remapping
// fails at the new size (so the caller skips evaluating this frame rather than
// slicing out of bounds).
bool ensure_probe_mapped(FrameProbe& probe, const TemplateStore& templates,
                         const Viewport& viewport, const cv::Mat& frame,
                         const PointMapStore& point_maps = {},
                         const OcrModelFolder& ocr_model = {});

// Clears any temporal state on `probe` (called on load_state / reset).
void reset_probe_state(FrameProbe& probe);

// The probe's result on a BGR frame of the size it was mapped for at daemon
// timestamp `t_ms`. Returns std::nullopt when a temporal probe skips this
// frame (e.g. core.motion_flow@1 with `t_ms - prev_t_ms < min_dt_ms`).
// Template placements are normalized to the game picture.
std::optional<ProbeResult> evaluate_probe(FrameProbe& probe,
                                          const cv::Mat& frame,
                                          double t_ms = 0.0);

// The probe's result in the frame loop, where `frame` is `seq`: that of a slow
// probe (core.camera_place@1, core.ocr@1, core.pixel_shifts@1) is of an earlier
// frame, once `thread` has read it (its exchange); any other is
// evaluate_probe's.
std::optional<ProbeResult> exchange_probe(FrameProbe& probe,
                                          const cv::Mat& frame,
                                          std::int64_t seq, double t_ms,
                                          ReadThread& thread);

}  // namespace gamepilot
