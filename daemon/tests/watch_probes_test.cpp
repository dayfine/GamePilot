// The watch page's probe list (watch_probes.h): results matched to probes by
// id, a probe with no result this frame keeping its last one, and a blob
// probe's blobs in the list.

#include "watch_probes.h"

#include <string>
#include <utility>
#include <vector>

#include "check.h"

using namespace gamepilot;

namespace {

FrameProbe probe(const std::string& id, std::string_view kind) {
  FrameProbe probe;
  probe.spec.id = id;
  probe.spec.kind = std::string(kind);
  probe.spec.box = Box{0, 0, 1, 1};
  return probe;
}

ColorStats stats(double red) {
  ColorStats result;
  result.mean = {red, 0, 0};
  return result;
}

FindResult one_blob() {
  FindResult found;
  Blob blob;
  blob.box = cv::Rect(960, 540, 100, 50);
  blob.area = 2500;
  found.blobs.push_back(blob);
  return found;
}

const pa::JsonObject& entry(const pa::JsonObject& list, std::size_t i) {
  return *list.get_array("probes")->operator[](i).to_object();
}

// A probe that gives no result this frame (a core.motion_flow@1 inside its
// min_dt_ms) sits before the herd's core.find@1: the find's result stays on
// the find, not on the probe before it, and the blob comes through.
void check_results_by_id() {
  WatchProbes watch;
  const std::vector<FrameProbe> probes{probe("menu", kColorStatsKind),
                                       probe("flow", kMotionFlowKind),
                                       probe("herd", kFindKind)};
  watch.note({{"menu", stats(10)}, {"herd", one_blob()}});
  const pa::JsonObject list = watch.list(7, probes);
  CHECK(list.get_integer_default("seq") == 7);
  CHECK(list.get_array("probes")->size() == 3);
  CHECK(*entry(list, 1).get_string("id") == "flow");
  CHECK(entry(list, 1).get_object("result") == nullptr);
  const pa::JsonObject& herd = entry(list, 2);
  CHECK(*herd.get_string("id") == "herd");
  CHECK(*herd.get_string("kind") == "core.find@1");
  const pa::JsonObject* result = herd.get_object("result");
  CHECK(result != nullptr && *result->get_string("kind") == "core.find@1");
  CHECK(result != nullptr && result->get_array("blobs")->size() == 1);
  const pa::JsonObject* menu = entry(list, 0).get_object("result");
  CHECK(menu != nullptr && *menu->get_string("kind") == "core.color_stats@1");
}

// A frame without a probe's result keeps the last one noted for it, even one
// noted between two lists; an unsubscribed probe's result is forgotten.
void check_latest_kept() {
  WatchProbes watch;
  const std::vector<FrameProbe> both{probe("menu", kColorStatsKind),
                                     probe("herd", kFindKind)};
  watch.note({{"herd", one_blob()}});
  watch.note({{"menu", stats(10)}});
  pa::JsonObject list = watch.list(1, both);
  CHECK(entry(list, 1).get_object("result") != nullptr);
  watch.list(2, {probe("menu", kColorStatsKind)});
  list = watch.list(3, both);
  CHECK(entry(list, 1).get_object("result") == nullptr);
}

}  // namespace

int main() {
  check_results_by_id();
  check_latest_kept();
  return TEST_RESULT();
}
