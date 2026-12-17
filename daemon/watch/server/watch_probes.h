// The watch page's probe list (the `probes` event): every probe the watched
// client subscribes, a race's and an await's alike, in subscription order,
// each with its id, kind, box and latest result.
//
// A frame's results hold only the probes that gave one: a probe that could
// not be mapped, or a core.motion_flow@1 inside its min_dt_ms, gives none.
// Results are matched to probes by id, never by position, and such a probe
// keeps its last result (none before its first). The page gets the list a few
// times a second; every frame's results are noted, so a result given only
// between two lists is still shown.

#pragma once

#include <cstdint>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "Common/Cpp/Json/JsonObject.h"
#include "probe_evaluation.h"
#include "probes.h"

namespace gamepilot {

namespace pa = PokemonAutomation;

class WatchProbes {
 public:
  // A frame's results, each the latest for its probe.
  void note(const std::vector<std::pair<std::string, ProbeResult>>& results);

  // The `probes` event's data for frame `seq`: {seq, probes: [{id, kind, box,
  // result?}]}, each probe with its latest result. Forgets the results of
  // probes no longer subscribed.
  pa::JsonObject list(std::int64_t seq, const std::vector<FrameProbe>& probes);

 private:
  // Probe id -> its latest result.
  std::unordered_map<std::string, ProbeResult> latest_;
};

}  // namespace gamepilot
