#include "watch_probes.h"

#include <unordered_set>

#include "rpc.h"

namespace gamepilot {

namespace {

pa::JsonObject box_json(const Box& box) {
  pa::JsonObject json;
  json["x"] = box.x;
  json["y"] = box.y;
  json["w"] = box.w;
  json["h"] = box.h;
  return json;
}

}  // namespace

void WatchProbes::note(
    const std::vector<std::pair<std::string, ProbeResult>>& results) {
  for (const auto& [id, result] : results) {
    latest_.insert_or_assign(id, result);
  }
}

pa::JsonObject WatchProbes::list(std::int64_t seq,
                                 const std::vector<FrameProbe>& probes) {
  std::unordered_set<std::string> subscribed;
  pa::JsonArray list;
  for (const FrameProbe& probe : probes) {
    subscribed.insert(probe.spec.id);
    pa::JsonObject json;
    json["id"] = probe.spec.id;
    json["kind"] = probe.spec.kind;
    json["box"] = box_json(probe.spec.box);
    if (const auto it = latest_.find(probe.spec.id); it != latest_.end()) {
      json["result"] = probe_result_json(it->second);
    }
    list.push_back(std::move(json));
  }
  std::erase_if(latest_, [&](const auto& entry) {
    return !subscribed.contains(entry.first);
  });
  pa::JsonObject shown;
  shown["seq"] = seq;
  shown["probes"] = std::move(list);
  return shown;
}

}  // namespace gamepilot
