// core.keyframe_match@1 on real Area Zero frames: the rock spot's frame from
// run 99.48-1 (where the walk should stop) fits both references, a decoy frame
// from run 99.51-2 (the far reference only) does not fit the near one. The
// numbers are the offline study's (km.py), within SIFT's run-to-run noise.

#include "keyframe_match.h"

#include <cmath>
#include <fstream>
#include <iterator>
#include <opencv2/imgcodecs.hpp>
#include <optional>
#include <string>
#include <variant>

#include "check.h"
#include "probe_evaluation.h"
#include "rpc.h"
#include "template_store.h"

using namespace gamepilot;

namespace {

std::string read_file(const std::string& path) {
  std::ifstream in(path, std::ios::binary);
  return std::string(std::istreambuf_iterator<char>(in), {});
}

std::string upload(TemplateStore& templates, const std::string& name) {
  const std::optional<std::string> hash = templates.add_png(
      read_file(std::string(GAMEPILOT_SV_LANDMARKS_DIR) + "/" + name));
  CHECK(hash.has_value());
  return hash.value_or("");
}

ProbeSpec rock_spot_probe(TemplateStore& templates) {
  ProbeSpec spec{.id = "rock_spot",
                 .kind = std::string(kKeyframeMatchKind),
                 .box = Box{0, 0, 1, 250.0 / 360},
                 .delivery = "latest"};
  spec.keyframe.references = {
      upload(templates, "area-zero-rock-spot-ref-near.png"),
      upload(templates, "area-zero-rock-spot-ref-far.png")};
  spec.keyframe.exclude = {
      Box{270.0 / 640, 120.0 / 360, 100.0 / 640, 240.0 / 360},
      Box{500.0 / 640, 230.0 / 360, 140.0 / 640, 130.0 / 360}};
  return spec;
}

KeyframeMatch match_frame(FrameProbe& probe, const std::string& name) {
  const cv::Mat frame = cv::imread(std::string(GAMEPILOT_SV_IMAGES_DIR) +
                                   "/keyframe-area-zero/" + name);
  CHECK(!frame.empty());
  reset_probe_state(probe);
  const std::optional<ProbeResult> result = evaluate_probe(probe, frame, 0);
  const auto* match = result ? std::get_if<KeyframeMatch>(&*result) : nullptr;
  CHECK(match != nullptr && match->hits.size() == 2);
  return match != nullptr ? *match : KeyframeMatch{};
}

void check_rock_spot() {
  TemplateStore templates;
  FrameProbe probe =
      map_probe(rock_spot_probe(templates), templates, Viewport{}, 960, 540);
  const KeyframeMatch spot = match_frame(probe, "rock-spot-99.48-1.jpg");
  if (spot.hits.size() == 2) {
    const KeyframeHit& near_hit = spot.hits[0];
    const KeyframeHit& far_hit = spot.hits[1];
    std::fprintf(stderr, "spot near %d %.3f %.4f far %d %.3f %.4f\n",
                 near_hit.inliers, near_hit.scale, near_hit.dx, far_hit.inliers,
                 far_hit.scale, far_hit.dx);
    // km.py: near 49 inliers at scale 1.08, far 55 at scale 1.10.
    CHECK(near_hit.inliers >= 40 && std::abs(near_hit.scale - 1.08) < 0.05);
    CHECK(far_hit.inliers >= 30 && far_hit.scale > 0.85 &&
          far_hit.scale < 1.15);
  }
  const KeyframeMatch decoy = match_frame(probe, "decoy-99.51-2.jpg");
  if (decoy.hits.size() == 2) {
    std::fprintf(stderr, "decoy near %d far %d %.3f\n", decoy.hits[0].inliers,
                 decoy.hits[1].inliers, decoy.hits[1].scale);
    // km.py: near 24, far 50 at scale 1.09: only the far reference fits.
    CHECK(decoy.hits[0].inliers < 40);
    CHECK(decoy.hits[1].inliers >= 30);
  }
}

void check_min_dt_and_unknown_reference() {
  TemplateStore templates;
  ProbeSpec spec = rock_spot_probe(templates);
  spec.keyframe.min_dt_ms = 250;
  FrameProbe probe = map_probe(spec, templates, Viewport{}, 960, 540);
  const cv::Mat frame(540, 960, CV_8UC3, cv::Scalar(40, 60, 50));
  CHECK(evaluate_probe(probe, frame, 1000).has_value());
  CHECK(!evaluate_probe(probe, frame, 1100).has_value());
  const std::optional<ProbeResult> flat = evaluate_probe(probe, frame, 1250);
  const auto* none = flat ? std::get_if<KeyframeMatch>(&*flat) : nullptr;
  CHECK(none != nullptr && none->hits.size() == 2 &&
        none->hits[0].inliers == 0);
  spec.keyframe.references.push_back("no-such-hash");
  bool refused = false;
  try {
    map_probe(spec, templates, Viewport{}, 960, 540);
  } catch (const RpcError&) {
    refused = true;
  }
  CHECK(refused);
}

}  // namespace

int main() {
  check_rock_spot();
  check_min_dt_and_unknown_reference();
  return TEST_RESULT();
}
