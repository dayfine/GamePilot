// Submitted command batches in wall time, for a live backend: each press and
// wait becomes a timed key and stick segment that the server hands to the
// controller when its start time comes. Batches run one after another, as in
// InputSchedule (schedule.h), but nothing is rounded to frames: the device
// times each segment itself. A zero-length hold, cooldown or wait makes no
// segment, so presses with cooldown_ms 0 follow one another with no neutral
// between.

#pragma once

#include <deque>
#include <optional>
#include <string>
#include <vector>

#include "backend.h"
#include "schedule.h"

namespace gamepilot {

struct KeySegment {
  double start_ms = 0;  // daemon clock
  double ms = 0;        // how long `keys` and `sticks` are held
  KeyMask keys = 0;
  Sticks sticks;
  // Set on the batch's first segment only. A batch with no time in it (every
  // hold, cooldown and wait 0) has no segments and ends when it starts.
  std::optional<std::string> batch_start;
};

struct EndedBatch {
  std::string batch_id;
  double end_ms = 0;
};

class LiveSchedule {
 public:
  // Queues a batch after the queued ones (or at `now_ms` when idle), and no
  // earlier than `start_at_t_ms` when given; returns its start time.
  double submit(std::string batch_id, const std::vector<InputCommand>& commands,
                double now_ms,
                std::optional<double> start_at_t_ms = std::nullopt);

  // Removes and returns, in order, the segments that start at or before
  // `now_ms`.
  std::vector<KeySegment> take_due(double now_ms);

  // Removes and returns, in order, the batches that ended at or before
  // `now_ms`.
  std::vector<EndedBatch> take_finished(double now_ms);

  // The next segment start or batch end, if any.
  std::optional<double> next_event_ms() const;

  void clear();

 private:
  std::deque<KeySegment> segments_;
  std::deque<EndedBatch> batches_;
  double end_ms_ = 0;  // when the last queued batch ends
};

}  // namespace gamepilot
