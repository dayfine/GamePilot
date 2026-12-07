// Records every client controller state change to `inputs.tsv` in the run
// folder, in padbridge's TSV shape (dev/padbridge/README.md):
//
//   # t_ms	left_x	left_y	right_x	right_y	buttons (unix start <unix_ms>)
//   1520	0.0	0.0	0.0	0.0	A
//   1610	0.0	0.0	0.0	0.0	
//
// `t_ms` is the daemon clock in integer ms (same timebase as wire.jsonl and
// frames/index.jsonl: `unix start + t_ms` is Unix ms). Consecutive identical
// states (padbridge's hold renewals, Drive by Hand's back-to-back stick tilts)
// are collapsed into one row. The file is opened lazily on the first non-empty
// state so an idle session writes nothing. A write error is reported once and
// skipped: the run goes on.

#pragma once

#include <cstdint>
#include <string>

#include "Common/Cpp/Filesystem/FileIO.h"
#include "backend.h"
#include "rpc.h"

namespace gamepilot {

// The header line naming the columns and the daemon clock's Unix zero.
std::string input_record_header(std::int64_t unix_start_ms);

// One TSV line for controller state (`keys`, `sticks`) at daemon time `t_ms`.
std::string input_record_line(double t_ms, KeyMask keys, const Sticks& sticks);

class InputRecord {
 public:
  InputRecord(std::string folder, double clock_zero_unix_ms);
  InputRecord(const InputRecord&) = delete;
  InputRecord& operator=(const InputRecord&) = delete;

  // Records a controller state change at daemon time `t_ms`. Unchanged states
  // (including neutral before any input) are ignored.
  void record(double t_ms, KeyMask keys, const Sticks& sticks);

  // Records a return to neutral at `t_ms` if any button or stick is held.
  void release(double t_ms);

  bool held() const;
  std::int64_t count() const { return count_; }

 private:
  struct State {
    KeyMask keys = 0;
    double lx = 0;
    double ly = 0;
    double rx = 0;
    double ry = 0;
    bool operator==(const State&) const = default;
  };

  bool ensure_open();
  void warn();

  std::string folder_;
  std::int64_t unix_start_ms_ = 0;
  pa::FileIO file_;
  State last_;
  std::int64_t count_ = 0;
  bool warned_ = false;
};

}  // namespace gamepilot
