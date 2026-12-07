#include "input_record.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <utility>

#include "rpc.h"

namespace gamepilot {

namespace {

double round_stick(double value) {
  const double clamped = std::clamp(value, -1.0, 1.0);
  const double rounded = std::round(clamped * 100.0) / 100.0;
  return rounded == 0.0 ? 0.0 : rounded;
}

std::string format_stick(double value) {
  char buf[16];
  std::snprintf(buf, sizeof buf, "%.2f", round_stick(value));
  std::string text(buf);
  if (text.size() >= 4 && text.back() == '0') {
    text.pop_back();
  }
  return text;
}

}  // namespace

std::string input_record_header(std::int64_t unix_start_ms) {
  return "# t_ms\tleft_x\tleft_y\tright_x\tright_y\tbuttons (unix start " +
         std::to_string(unix_start_ms) + ")\n";
}

std::string input_record_line(double t_ms, KeyMask keys, const Sticks& sticks) {
  const std::int64_t ms = std::llround(std::max(0.0, t_ms));
  return std::to_string(ms) + "\t" + format_stick(sticks.left.x) + "\t" +
         format_stick(sticks.left.y) + "\t" + format_stick(sticks.right.x) +
         "\t" + format_stick(sticks.right.y) + "\t" + button_names(keys) + "\n";
}

InputRecord::InputRecord(std::string folder, double clock_zero_unix_ms)
    : folder_(std::move(folder)),
      unix_start_ms_(std::llround(clock_zero_unix_ms)) {}

bool InputRecord::held() const { return last_ != State{}; }

void InputRecord::record(double t_ms, KeyMask keys, const Sticks& sticks) {
  const State next{keys, round_stick(sticks.left.x), round_stick(sticks.left.y),
                   round_stick(sticks.right.x), round_stick(sticks.right.y)};
  if (next == last_) {
    return;
  }
  last_ = next;
  if (!ensure_open()) {
    return;
  }
  const std::string line = input_record_line(t_ms, keys, sticks);
  if (file_.write(line) != line.size()) {
    warn();
    return;
  }
  file_.flush();
  count_++;
}

void InputRecord::release(double t_ms) { record(t_ms, 0, Sticks{}); }

bool InputRecord::ensure_open() {
  if (file_.is_open()) {
    return true;
  }
  if (warned_) {
    return false;
  }
  if (!file_.open(folder_ + "/inputs.tsv",
                  pa::FileMode::WRITE | pa::FileMode::BINARY)) {
    warn();
    return false;
  }
  const std::string header = input_record_header(unix_start_ms_);
  if (file_.write(header) != header.size()) {
    warn();
    return false;
  }
  file_.flush();
  return true;
}

void InputRecord::warn() {
  if (!warned_) {
    warned_ = true;
    std::fprintf(stderr, "daemon: cannot write inputs.tsv in %s\n",
                 folder_.c_str());
  }
}

}  // namespace gamepilot
