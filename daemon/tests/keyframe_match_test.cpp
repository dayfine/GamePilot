// core.keyframe_match@1 on synthetic textured frames: a shifted and scaled view
// of a scene matches its reference with the expected shift and scale, while a
// different scene does not.

#include "keyframe_match.h"

#include <cmath>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <optional>
#include <string>
#include <variant>
#include <vector>

#include "check.h"
#include "probe_evaluation.h"
#include "rpc.h"
#include "template_store.h"

using namespace gamepilot;

namespace {

cv::Mat make_scene(int seed) {
  cv::Mat img(360, 640, CV_8UC3, cv::Scalar(40, 50, 45));
  cv::RNG rng(static_cast<std::uint64_t>(seed));
  for (int i = 0; i < 90; ++i) {
    const cv::Point c(rng.uniform(30, 610), rng.uniform(30, 330));
    const int r = rng.uniform(8, 34);
    const cv::Scalar col(rng.uniform(40, 240), rng.uniform(40, 240),
                         rng.uniform(40, 240));
    if (i % 3 == 0) {
      cv::circle(img, c, r, col, -1);
    } else if (i % 3 == 1) {
      cv::rectangle(img, cv::Rect(c.x - r, c.y - r / 2, r * 2, r), col, -1);
    } else {
      const std::vector<cv::Point> tri = {
          {c.x, c.y - r}, {c.x - r, c.y + r}, {c.x + r, c.y + r}};
      cv::fillConvexPoly(img, tri, col);
    }
  }
  return img;
}

cv::Mat make_noise_scene(int seed) {
  cv::Mat img(360, 640, CV_8UC3);
  cv::RNG rng(static_cast<std::uint64_t>(seed));
  rng.fill(img, cv::RNG::UNIFORM, 20, 235);
  cv::GaussianBlur(img, img, cv::Size(9, 9), 2.0);
  return img;
}

std::string upload_mat(TemplateStore& templates, const cv::Mat& img) {
  std::vector<unsigned char> png;
  CHECK(cv::imencode(".png", img, png));
  const std::string bytes(reinterpret_cast<const char*>(png.data()),
                          png.size());
  const std::optional<std::string> hash = templates.add_png(bytes);
  CHECK(hash.has_value());
  return hash.value_or("");
}

ProbeSpec make_probe(TemplateStore& templates, const cv::Mat& ref_a,
                     const cv::Mat& ref_b) {
  ProbeSpec spec{.id = "kf",
                 .kind = std::string(kKeyframeMatchKind),
                 .box = Box{0, 0, 1, 1},
                 .delivery = "latest"};
  spec.keyframe.references = {upload_mat(templates, ref_a),
                              upload_mat(templates, ref_b)};
  return spec;
}

KeyframeMatch match_frame(FrameProbe& probe, const cv::Mat& frame) {
  reset_probe_state(probe);
  const std::optional<ProbeResult> result = evaluate_probe(probe, frame, 0);
  const auto* match = result ? std::get_if<KeyframeMatch>(&*result) : nullptr;
  CHECK(match != nullptr && match->hits.size() == 2);
  return match != nullptr ? *match : KeyframeMatch{};
}

void check_shifted_and_scaled() {
  const cv::Mat ref_a = make_scene(101);
  const cv::Mat ref_b = make_noise_scene(202);
  TemplateStore templates;
  FrameProbe probe =
      map_probe(make_probe(templates, ref_a, ref_b), templates, Viewport{}, 640,
                360);

  // Warp ref_a right by 48 px and scale by 1.10 around its centre; the probe
  // fits frame -> reference, so scale is 1 / 1.10 and dx is -(48 / 1.10) / 640.
  const cv::Matx23d warp(1.10, 0.0, 48.0 - 0.10 * 320.0, 0.0, 1.10,
                         -0.10 * 180.0);
  cv::Mat shifted;
  cv::warpAffine(ref_a, shifted, warp, ref_a.size(), cv::INTER_LINEAR,
                 cv::BORDER_CONSTANT, cv::Scalar(40, 50, 45));

  const KeyframeMatch m = match_frame(probe, shifted);
  if (m.hits.size() == 2) {
    CHECK(m.hits[0].inliers >= 30);
    CHECK(std::abs(m.hits[0].scale - (1.0 / 1.10)) < 0.05);
    CHECK(std::abs(m.hits[0].dx - (-(48.0 / 1.10) / 640.0)) < 0.03);
    CHECK(std::abs(m.hits[0].dy) < 0.03);
    CHECK(m.hits[1].inliers < 10);
  }
}

void check_min_dt_and_unknown_reference() {
  const cv::Mat ref_a = make_scene(101);
  const cv::Mat ref_b = make_scene(202);
  TemplateStore templates;
  ProbeSpec spec = make_probe(templates, ref_a, ref_b);
  spec.keyframe.min_dt_ms = 250;
  FrameProbe probe = map_probe(spec, templates, Viewport{}, 640, 360);
  const cv::Mat flat_frame(360, 640, CV_8UC3, cv::Scalar(40, 60, 50));
  CHECK(evaluate_probe(probe, flat_frame, 1000).has_value());
  CHECK(!evaluate_probe(probe, flat_frame, 1100).has_value());
  const std::optional<ProbeResult> flat =
      evaluate_probe(probe, flat_frame, 1250);
  const auto* none = flat ? std::get_if<KeyframeMatch>(&*flat) : nullptr;
  CHECK(none != nullptr && none->hits.size() == 2 &&
        none->hits[0].inliers == 0);
  spec.keyframe.references.push_back("no-such-hash");
  bool refused = false;
  try {
    map_probe(spec, templates, Viewport{}, 640, 360);
  } catch (const RpcError&) {
    refused = true;
  }
  CHECK(refused);
}

}  // namespace

int main() {
  check_shifted_and_scaled();
  check_min_dt_and_unknown_reference();
  return TEST_RESULT();
}
