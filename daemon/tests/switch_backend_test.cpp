// The Switch backend without a console: the key mapping, the wall-time input
// schedule, the capture ring's gaps and heartbeat, a recorded clip played at
// its own rate, the latency harness (on time the test sets, and on
// FakeSwitch), and `status` from a second connection while a client is served.

#include "switch_backend.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <memory>
#include <mutex>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/videoio.hpp>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "check.h"
#include "comes_true.h"
#include "fake_console.h"
#include "live_schedule.h"
#include "net.h"
#include "press_latency.h"
#include "rpc.h"
#include "server.h"

using namespace gamepilot;
using test::comes_true;
using test::kPatience;

namespace {

constexpr KeyMask kA = 1u << 0;
constexpr KeyMask kB = 1u << 1;
constexpr KeyMask kRight = 1u << 4;
constexpr KeyMask kLeft = 1u << 5;
constexpr KeyMask kUp = 1u << 6;
constexpr KeyMask kDown = 1u << 7;

void sleep_ms(int ms) {
  std::this_thread::sleep_for(std::chrono::milliseconds(ms));
}

// A hold or cooldown that outlasts kPatience: what comes before its end came
// because something cut it short.
constexpr double kLongHoldMs = 60000;

void check_key_mapping() {
  // Report 0x30's byte 5: Down, Up, Right, Left in bits 0-3.
  CHECK(pro_buttons_for_keys(kUp | kRight).button5 == 0x06);
  CHECK(pro_buttons_for_keys(kDown | kLeft).button5 == 0x09);
  // Opposite arrows cancel.
  CHECK(pro_buttons_for_keys(kUp | kDown).button5 == 0);
  CHECK(pro_buttons_for_keys(kLeft | kRight | kA).button5 == 0);
  // Home in byte 4 bit 4; X and Y in byte 3 bits 1 and 0, beside A.
  CHECK(pro_buttons_for_keys(button_mask("Home")).button4 == 0x10);
  CHECK(pro_buttons_for_keys(button_mask("X") | kA).button3 == 0x0a);
  CHECK(pro_buttons_for_keys(button_mask("Y")).button3 == 0x01);
  // ZL in byte 5 bit 7, beside L.
  CHECK(pro_buttons_for_keys(button_mask("ZL")).button5 == 0x80);
  // Plus and Minus (v1.17) are the GBA app's Start and Select: byte 4 bits 1
  // and 0.
  CHECK(pro_buttons_for_keys(button_mask("Plus")).button4 == 0x02);
  CHECK(pro_buttons_for_keys(button_mask("Minus")).button4 == 0x01);
  // The left stick's click (v1.18) in byte 4 bit 3
  // (PABotBase2_OemController's).
  CHECK(pro_buttons_for_keys(button_mask("LStick")).button4 == 0x08);
  // The right stick's click (v1.25) in byte 4 bit 2.
  CHECK(pro_buttons_for_keys(button_mask("RStick")).button4 == 0x04);
  CHECK(pro_buttons_for_keys(button_mask("Start")).button4 == 0x02);
  // ZR in byte 3 bit 7, beside R.
  CHECK(pro_buttons_for_keys(button_mask("ZR")).button3 == 0x80);
}

bool axes_are(const std::uint8_t (&bytes)[3], std::uint16_t x,
              std::uint16_t y) {
  const StickAxes axes = pro_stick_axes(bytes);
  return axes.x == x && axes.y == y;
}

// encode_joystick<1874, 320>()'s 12-bit axes: 2048 centred, +y up; a tilt
// inside the unit circle scaled onto the registering range, one on or past
// it pushed out to the square's edge.
void check_stick_encoding() {
  const ProButtons centred = neutral_pro_buttons();
  CHECK(pro_stick_bytes({}) ==
        (std::array<std::uint8_t, 3>{centred.left_joystick[0],
                                     centred.left_joystick[1],
                                     centred.left_joystick[2]}));
  const struct {
    StickPosition position;
    std::uint16_t x;
    std::uint16_t y;
  } kCases[] = {
      {{0, 0}, 2048, 2048},       {{0, 1}, 2048, 4095},
      {{1, 0}, 4095, 2048},       {{-1, 0}, 0, 2048},
      {{0, -1}, 2048, 0},         {{0.5, 0}, 2999, 2048},
      {{0.5, 0.866}, 2912, 3544}, {{0, -0.25}, 2048, 1486},
      {{0.8, 0.8}, 4095, 4095},
  };
  for (const auto& c : kCases) {
    const ProButtons buttons =
        pro_buttons_for_state(kA, Sticks{c.position, {}});
    CHECK(axes_are(buttons.left_joystick, c.x, c.y));
    CHECK(axes_are(buttons.right_joystick, 2048, 2048));
    CHECK(buttons.button3 == 0x08);
  }
  const ProButtons look = pro_buttons_for_state(0, Sticks{{}, {-1, 0}});
  CHECK(axes_are(look.right_joystick, 0, 2048));
  CHECK(axes_are(look.left_joystick, 2048, 2048));
}

void check_live_schedule() {
  LiveSchedule schedule;
  InputCommand press;
  press.buttons = kA;
  press.hold_ms = 100;
  press.cooldown_ms = 50;
  InputCommand wait;
  wait.is_wait = true;
  wait.wait_ms = 200;
  CHECK(schedule.submit("b1", {press, wait}, 1000) == 1000);
  // Queued after b1, which ends at 1350.
  CHECK(schedule.submit("b2", {press}, 1100) == 1350);
  CHECK(schedule.next_event_ms() == 1000.0);

  const auto first = schedule.take_due(1000);
  CHECK(first.size() == 1 && first[0].keys == kA && first[0].ms == 100);
  CHECK(first.size() == 1 && first[0].batch_start == "b1");
  const auto next = schedule.take_due(1349);
  CHECK(next.size() == 2);
  CHECK(next[0].start_ms == 1100 && next[0].keys == 0 && next[0].ms == 50);
  CHECK(next[1].start_ms == 1150 && next[1].ms == 200);
  CHECK(!next[0].batch_start && !next[1].batch_start);
  CHECK(schedule.take_finished(1349).empty());
  const auto ended = schedule.take_finished(1350);
  CHECK(ended.size() == 1 && ended[0].batch_id == "b1");
  schedule.clear();
  CHECK(!schedule.next_event_ms());

  // A tilt holds with its press and is centred in the cooldown; a stick not
  // given stays centred.
  InputCommand tilt;
  tilt.buttons = kA;
  tilt.left_stick = StickPosition{0, 1};
  tilt.hold_ms = 100;
  const auto segments = [&] {
    schedule.submit("b3", {tilt}, 2000);
    return schedule.take_due(2100);
  }();
  CHECK(segments.size() == 2);
  if (segments.size() == 2) {
    CHECK(segments[0].keys == kA && segments[0].sticks.left.y == 1 &&
          segments[0].sticks.right.x == 0 && segments[0].sticks.right.y == 0);
    CHECK(segments[1].keys == 0 && segments[1].ms == 0 &&
          segments[1].sticks.left.y == 0);
  }
  schedule.clear();

  // start_at_t_ms (v1.21): holds until the requested clock time, starts at
  // once when already in the past, and still waits for queued batches.
  CHECK(schedule.submit("t1", {press}, 3000, 3500.0) == 3500.0);
  CHECK(schedule.next_event_ms() == 3500.0);
  CHECK(schedule.take_due(3499.9).empty());
  const auto on_time = schedule.take_due(3500.0);
  CHECK(on_time.size() == 1 && on_time[0].start_ms == 3500.0 &&
        on_time[0].keys == kA);
  // t1 ends at 3650; a batch asking for 3100 queues after t1 at 3650.
  CHECK(schedule.submit("t2", {press}, 3550, 3100.0) == 3650.0);
  // Idle with a past start_at_t_ms starts at now_ms.
  schedule.clear();
  CHECK(schedule.submit("t3", {press}, 4000, 3900.0) == 4000.0);
  schedule.clear();

  // Two presses chained with cooldown_ms == 0 omit the intermediate neutral
  // release while keeping the batch's final release.
  InputCommand hold_b;
  hold_b.buttons = kB;
  hold_b.hold_ms = 100;
  hold_b.cooldown_ms = 0;
  InputCommand hold_b_down;
  hold_b_down.buttons = kB | kDown;
  hold_b_down.hold_ms = 50;
  hold_b_down.cooldown_ms = 0;
  CHECK(schedule.submit("chain0", {hold_b, hold_b_down}, 5000) == 5000);
  const auto chained = schedule.take_due(5200);
  CHECK(chained.size() == 3);
  if (chained.size() == 3) {
    CHECK(chained[0].start_ms == 5000 && chained[0].ms == 100 &&
          chained[0].keys == kB);
    CHECK(chained[1].start_ms == 5100 && chained[1].ms == 50 &&
          chained[1].keys == (kB | kDown));
    CHECK(chained[2].start_ms == 5150 && chained[2].ms == 0 &&
          chained[2].keys == 0);
  }
  schedule.clear();

  // A non-zero cooldown mid-batch still emits a neutral segment between
  // presses.
  InputCommand hold_b_gap = hold_b;
  hold_b_gap.cooldown_ms = 25;
  CHECK(schedule.submit("chain25", {hold_b_gap, hold_b}, 6000) == 6000);
  const auto gapped = schedule.take_due(6300);
  CHECK(gapped.size() == 4);
  if (gapped.size() == 4) {
    CHECK(gapped[0].start_ms == 6000 && gapped[0].ms == 100 &&
          gapped[0].keys == kB);
    CHECK(gapped[1].start_ms == 6100 && gapped[1].ms == 25 &&
          gapped[1].keys == 0);
    CHECK(gapped[2].start_ms == 6125 && gapped[2].ms == 100 &&
          gapped[2].keys == kB);
    CHECK(gapped[3].start_ms == 6225 && gapped[3].ms == 0 &&
          gapped[3].keys == 0);
  }
  schedule.clear();

  // A single press with cooldown_ms == 0 still emits its trailing release.
  CHECK(schedule.submit("single0", {hold_b}, 7000) == 7000);
  const auto single = schedule.take_due(7200);
  CHECK(single.size() == 2);
  if (single.size() == 2) {
    CHECK(single[0].start_ms == 7000 && single[0].ms == 100 &&
          single[0].keys == kB);
    CHECK(single[1].start_ms == 7100 && single[1].ms == 0 &&
          single[1].keys == 0);
  }
}

// Frame 1 at once, then frames 2..`total` as fast as they go once `open()` is
// called, then stalls until destroyed.
class GatedSource : public FrameSource {
 public:
  explicit GatedSource(int total) : total_(total) {}
  ~GatedSource() override { finish(); }

  bool read(cv::Mat& frame) override {
    std::unique_lock<std::mutex> guard(lock_);
    if (served_ > 0) {
      changed_.wait(guard,
                    [&] { return finished_ || (open_ && served_ < total_); });
      if (finished_) {
        return false;
      }
    }
    served_++;
    frame = cv::Mat(4, 4, CV_8UC3, cv::Scalar::all(served_));
    return true;
  }
  double frame_rate() const override { return 60; }

  void open() {
    std::lock_guard<std::mutex> guard(lock_);
    open_ = true;
    changed_.notify_all();
  }
  void finish() {
    std::lock_guard<std::mutex> guard(lock_);
    finished_ = true;
    changed_.notify_all();
  }

 private:
  std::mutex lock_;
  std::condition_variable changed_;
  int total_;
  int served_ = 0;
  bool open_ = false;
  bool finished_ = false;
};

ThreadBeat capture_beat(const Backend& backend) {
  return backend.health().threads.at(0);
}

// A full ring drops the oldest frames; the reader sees the jump as one gap.
// A capture that stops delivering stops its heartbeat.
void check_gaps_and_stalled_capture() {
  const Clock clock;
  test::FakeConsole console(clock);
  auto owned = std::make_unique<GatedSource>(10);
  GatedSource& source = *owned;
  SwitchOptions options;
  options.ring_capacity = 3;
  SwitchBackend backend(std::move(owned), console.session, clock, options);
  CHECK(backend.info().timing == Timing::kLive);
  CHECK(backend.info().width == 4 && backend.info().height == 4);

  const auto first = backend.next_frame(100);
  CHECK(first && first->seq == 1);
  source.open();
  CHECK(comes_true([&] { return capture_beat(backend).seq >= 10; }));
  CHECK(capture_beat(backend).seq == 10);
  CHECK(backend.health().ring_depth == 3);
  const auto after = backend.next_frame(100);
  CHECK(after && after->seq == 8);
  CHECK(backend.health().gaps == 1);
  CHECK(backend.health().gap_frames == 6);  // 2..7

  // The source now stalls: the capture heartbeat stays where it was.
  const double beat_ms = capture_beat(backend).t_ms;
  sleep_ms(100);
  CHECK(capture_beat(backend).t_ms == beat_ms);
  CHECK(clock.now_ms() - beat_ms >= 100);
  source.finish();
}

// Delivers its first frame, then what the test scripts: `failures` failed
// reads, or failed reads until the `reopens_needed`th reopen, then frames
// again. The counts are read from the test's thread.
struct FailingSourceScript {
  int failures = 0;
  int reopens_needed = 0;
  bool can_recover = true;
  int reopen_ms = 0;  // how long a reopen blocks
};

struct FailingSourceCounts {
  std::atomic<int> reads{0};
  std::atomic<int> reopens{0};
};

class FailingSource : public FrameSource {
 public:
  FailingSource(FailingSourceScript script, FailingSourceCounts& counts)
      : script_(script), counts_(counts) {}

  bool read(cv::Mat& frame) override {
    const int read = ++counts_.reads;
    if (read > 1 && (read <= 1 + script_.failures ||
                     counts_.reopens < script_.reopens_needed)) {
      return false;
    }
    sleep_ms(1);
    frame = cv::Mat(4, 4, CV_8UC3, cv::Scalar::all(1));
    return true;
  }
  double frame_rate() const override { return 60; }
  bool can_recover() const override { return script_.can_recover; }
  bool reopen() override {
    const int reopens = ++counts_.reopens;
    sleep_ms(script_.reopen_ms);
    return reopens >= script_.reopens_needed;
  }

 private:
  FailingSourceScript script_;
  FailingSourceCounts& counts_;
};

// Whether the capture gets to frame `seq`.
bool captures_up_to(const Backend& backend, std::int64_t seq) {
  return comes_true([&] { return capture_beat(backend).seq >= seq; });
}

// A capture card whose reads fail for a while: the capture reads on, and
// reopens the card when that does not help. A source that ended is left alone.
void check_failed_reads() {
  const Clock clock;
  test::FakeConsole console(clock);
  const auto start = [&](FailingSourceScript script,
                         FailingSourceCounts& counts, double reopen_after_ms) {
    SwitchOptions options;
    options.reopen_after_ms = reopen_after_ms;
    return std::make_unique<SwitchBackend>(
        std::make_unique<FailingSource>(script, counts), console.session, clock,
        options);
  };
  constexpr double kNoReopenMs = 60000;
  {
    FailingSourceCounts counts;
    const auto backend = start({.failures = 3}, counts, kNoReopenMs);
    CHECK(captures_up_to(*backend, 5));
    CHECK(counts.reopens == 0);
  }
  {
    // The first reopen does not help, the second does.
    FailingSourceCounts counts;
    const auto backend = start({.reopens_needed = 2}, counts, 100);
    CHECK(captures_up_to(*backend, 5));
    CHECK(counts.reopens == 2);
  }
  {
    // Ended: one failed read ends the capture, though more would follow.
    FailingSourceCounts counts;
    const auto backend =
        start({.failures = 1, .can_recover = false}, counts, 0);
    CHECK(comes_true([&] { return counts.reads >= 2; }));
    sleep_ms(200);  // time for a read that must not come
    CHECK(counts.reads == 2);
    CHECK(counts.reopens == 0);
    CHECK(capture_beat(*backend).seq == 1);
  }
  {
    // Shutdown while no picture comes, and the retries do not spin.
    FailingSourceCounts counts;
    const double start_ms = clock.now_ms();
    auto backend = start({.reopens_needed = 1}, counts, kNoReopenMs);
    sleep_ms(200);
    CHECK(comes_true([&] { return counts.reads > 2; }));
    const int reads = counts.reads;
    CHECK(reads < (clock.now_ms() - start_ms) / 10);  // the pause is 50 ms
    const double stop_ms = clock.now_ms();
    backend.reset();
    CHECK(clock.now_ms() - stop_ms < 1000);
  }
  {
    // Reopens that keep failing leave the heartbeat on the last picture.
    FailingSourceCounts counts;
    const auto backend = start({.reopens_needed = 1000}, counts, 20);
    CHECK(comes_true([&] { return counts.reopens >= 2; }));
    CHECK(capture_beat(*backend).seq == 1);
  }
  {
    // Shutdown during a reopen: no read follows it.
    FailingSourceCounts counts;
    auto backend = start({.reopens_needed = 1, .reopen_ms = 500}, counts, 20);
    CHECK(comes_true([&] { return counts.reopens > 0; }));
    CHECK(counts.reopens == 1);
    const int reads = counts.reads;
    backend.reset();
    CHECK(counts.reads == reads);
  }
}

// A short clip made from Switch screenshots plays at its own frame rate.
void check_video_replay() {
  const std::string dir = GAMEPILOT_SWITCH_IMAGES_DIR;
  const std::vector<std::string> names = {"01-bag-items",
                                          "02-bag-key-items",
                                          "03-key-items-tmcase-selected",
                                          "04-tmcase-after-A",
                                          "05-tmcase-list",
                                          "07-tm-use-party",
                                          "12-forget-move-list",
                                          "16-summary-moves-after-teach"};
  const std::string clip = std::string(GAMEPILOT_TEST_OUTPUT_DIR) + "/clip.avi";
  constexpr double kFps = 60;
  {
    cv::VideoWriter writer(clip, cv::CAP_OPENCV_MJPEG,
                           cv::VideoWriter::fourcc('M', 'J', 'P', 'G'), kFps,
                           cv::Size(1920, 1080));
    CHECK(writer.isOpened());
    for (const std::string& name : names) {
      const cv::Mat image = cv::imread(dir + "/" + name + ".png");
      CHECK(image.cols == 1920 && image.rows == 1080);
      writer.write(image);
    }
  }

  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(open_video_replay(clip, clock), console.session, clock,
                        SwitchOptions{});
  CHECK(backend.info().width == 1920 && backend.info().height == 1080);
  CHECK(std::abs(backend.info().frame_rate - kFps) < 0.01);
  std::vector<FrameStamp> stamps;
  std::vector<double> means;
  for (int i = 0; i < 100 && stamps.size() < names.size(); i++) {
    if (const auto stamp = backend.next_frame(50)) {
      stamps.push_back(*stamp);
      means.push_back(cv::mean(backend.frame())[0]);
    }
  }
  CHECK(stamps.size() == names.size());
  if (stamps.size() != names.size()) {
    return;
  }
  for (std::size_t i = 0; i < stamps.size(); i++) {
    CHECK(stamps[i].seq == static_cast<std::int64_t>(i + 1));
  }
  // 7 frame periods from the first frame to the last, not as fast as decoding.
  const double span = stamps.back().t_ms - stamps.front().t_ms;
  const double expected = 1000.0 / kFps * static_cast<double>(names.size() - 1);
  CHECK(span >= expected - 5 && span <= expected + 100);
  // The frames are the screenshots, not one repeated.
  CHECK(means.front() != means.back());
}

// Time the test sets: the latency harness's clock, moved only by
// ScriptedScreen as the harness waits for frames.
class ManualClock : public Clock {
 public:
  double now_ms() const override { return now_ms_; }
  void set_ms(double t_ms) { now_ms_ = t_ms; }

 private:
  double now_ms_ = 0;
};

// A live backend on a ManualClock, for the latency harness: frame k shows the
// screen at k frame periods and is stamped then, or at `stall_end_ms` when it
// falls in [stall_start_ms, stall_end_ms) (the daemon stamps a frame when it
// takes it, and a host stall holds that up); a press shows from `response_ms`
// after it is queued, for as long as it holds. Waiting for a frame moves the
// clock to its stamp, or by the whole timeout when none comes by then.
class ScriptedScreen : public Backend {
 public:
  ScriptedScreen(ManualClock& clock, double frame_rate, double response_ms)
      : clock_(clock), response_ms_(response_ms) {
    info_.kind = "scripted";
    info_.frame_rate = frame_rate;
    info_.width = 4;
    info_.height = 4;
    info_.timing = Timing::kLive;
  }

  void stall(double start_ms, double end_ms) {
    stall_start_ms_ = start_ms;
    stall_end_ms_ = end_ms;
  }

  const BackendInfo& info() const override { return info_; }
  std::int64_t seq() const override { return seq_; }
  void set_keys(KeyMask) override {}
  std::int64_t step() override { return seq_; }
  cv::Mat frame() override {
    return cv::Mat(info_.height, info_.width, CV_8UC3,
                   cv::Scalar::all(bright(screen_ms(seq_)) ? 240 : 16));
  }
  std::int64_t load_state(const std::string&) override { return seq_; }
  std::int64_t save_state(const std::string&) override { return seq_; }
  void release() override {}

  std::optional<FrameStamp> next_frame(double timeout_ms) override {
    const double deadline_ms = clock_.now_ms() + timeout_ms;
    const double stamp_ms = stamp(seq_ + 1);
    if (stamp_ms > deadline_ms) {
      clock_.set_ms(deadline_ms);
      return std::nullopt;
    }
    seq_++;
    clock_.set_ms(std::max(clock_.now_ms(), stamp_ms));
    return FrameStamp{seq_, stamp_ms};
  }

  void queue_keys(KeyMask mask, const Sticks&, double ms) override {
    if (mask != 0) {
      presses_.push_back({clock_.now_ms() + response_ms_, ms});
    }
  }

 private:
  struct Shown {
    double from_ms;
    double hold_ms;
  };

  double screen_ms(std::int64_t k) const {
    return static_cast<double>(k) * 1000.0 / info_.frame_rate;
  }
  double stamp(std::int64_t k) const {
    const double t_ms = screen_ms(k);
    return t_ms >= stall_start_ms_ && t_ms < stall_end_ms_ ? stall_end_ms_
                                                           : t_ms;
  }
  bool bright(double t_ms) const {
    return std::any_of(presses_.begin(), presses_.end(), [&](const Shown& p) {
      return t_ms >= p.from_ms && t_ms < p.from_ms + p.hold_ms;
    });
  }

  ManualClock& clock_;
  double response_ms_;
  BackendInfo info_;
  std::int64_t seq_ = 0;
  std::vector<Shown> presses_;
  double stall_start_ms_ = 0;
  double stall_end_ms_ = 0;
};

// The latency harness on time the test sets: each press is measured at the
// first frame that shows it, the response time plus less than a frame. A
// frame the host took late is measured late: on a loaded CI runner a thread
// stalled over 100 ms, which is why this is not checked on wall time
// (check_latency_harness_on_fake_switch).
void check_latency_harness() {
  // 50 frames a second: every time here is a whole number of ms.
  constexpr double kFrameRate = 50;
  constexpr double kResponseMs = 50;
  PressLatencyPlan plan;
  plan.presses = 5;
  plan.settle_ms = 200;
  {
    ManualClock clock;
    ScriptedScreen screen(clock, kFrameRate, kResponseMs);
    const PressLatencyReport report =
        measure_press_latency(screen, clock, plan);
    CHECK(report.misses == 0);
    CHECK(report.latencies_ms.size() == 5);
    CHECK(report.frame_ms == 20);
    for (const double latency : report.latencies_ms) {
      CHECK(latency >= kResponseMs && latency < kResponseMs + report.frame_ms);
    }
  }
  {
    // The first press is sent at 200 ms and shows from 250 ms (the frame at
    // 260 ms), but the frames from 240 ms on are taken only at 400 ms.
    ManualClock clock;
    ScriptedScreen screen(clock, kFrameRate, kResponseMs);
    screen.stall(240, 400);
    const PressLatencyReport report =
        measure_press_latency(screen, clock, plan);
    CHECK(report.misses == 0);
    CHECK(report.latencies_ms.size() == 5);
    if (!report.latencies_ms.empty()) {
      CHECK(report.latencies_ms.front() == 200);
    }
    CHECK(percentile(report.latencies_ms, 0.8) < kResponseMs + report.frame_ms);
  }
  {
    // A response slower than the timeout: every press a miss.
    ManualClock clock;
    ScriptedScreen screen(clock, kFrameRate, plan.timeout_ms + 100);
    const PressLatencyReport report =
        measure_press_latency(screen, clock, plan);
    CHECK(report.misses == 5);
    CHECK(report.latencies_ms.empty());
  }
}

// The harness on FakeSwitch through the Switch backend, on wall time: each
// press reaches the board and is counted, measured or missed. How late a press
// shows is checked above: here every thread runs on the host's time, and a
// stall of a loaded runner (over 100 ms on macOS CI) puts a frame's stamp
// late, or lets the capture ring drop the frames that showed the press before
// the harness read them, or leaves the previous press on the frame it compares
// against.
void check_latency_harness_on_fake_switch() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 50, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  PressLatencyPlan plan;
  plan.presses = 5;
  plan.settle_ms = 200;
  const PressLatencyReport report = measure_press_latency(backend, clock, plan);
  CHECK(report.latencies_ms.size() + static_cast<std::size_t>(report.misses) ==
        5);
  const std::vector<BoardCommand> commands = console.board.commands();
  const auto held = std::count_if(
      commands.begin(), commands.end(), [&](const BoardCommand& c) {
        return c.message.milliseconds ==
                   static_cast<std::uint16_t>(plan.hold_ms) &&
               c.message.buttons.button3 != 0;
      });
  CHECK(held == 5);
}

// One connection to the server and the lines it received but not yet read.
struct TestClient {
  Socket socket;
  LineBuffer lines;
};

TestClient connect_client(std::uint16_t port) {
  return TestClient{connect_local(port), LineBuffer()};
}

// Writes one request line and reads up to its reply, skipping notifications.
std::string call(TestClient& client, const std::string& line) {
  CHECK(client.socket.send_all(line + "\n"));
  const auto deadline = std::chrono::steady_clock::now() + kPatience;
  while (std::chrono::steady_clock::now() < deadline) {
    while (auto reply = client.lines.next_line()) {
      if (reply->find("\"id\"") != std::string::npos) {
        return *reply;
      }
    }
    if (poll_readable({&client.socket}, 10)[0]) {
      const auto data = client.socket.receive_some();
      if (!data) {
        break;
      }
      client.lines.append(*data);
    }
  }
  return "";
}

// Whether a `status` comes to say that nobody holds the lease.
bool lease_comes_free(TestClient& client) {
  return comes_true([&] {
    return call(client, R"({"jsonrpc":"2.0","id":1,"method":"status"})")
               .find("\"lease\":null") != std::string::npos;
  });
}

// Whether each thread of a `status` reply has worked on a frame.
bool threads_have_frames(const pa::JsonValue& status) {
  const pa::JsonArray& threads =
      status.to_object()->get_object_throw("result").get_array_throw("threads");
  return std::all_of(threads.begin(), threads.end(),
                     [](const pa::JsonValue& thread) {
                       return thread.to_object()->get_integer_throw("seq") > 0;
                     });
}

// Two clients: both get `status`; the first to submit holds the input lease
// and the other's input is refused, naming it, until it releases; reads need
// no lease.
void check_two_clients_and_the_lease() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  ServerOptions options;
  options.port = 47977;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  TestClient client = connect_client(options.port);
  const std::string hello = call(
      client,
      R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"switch-test"}})");
  CHECK(hello.find("\"kind\":\"switch\"") != std::string::npos);
  const std::string submitted = call(
      client,
      R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"b1","commands":[{"wait_ms":1}]}})");
  CHECK(submitted.find("\"start_seq\"") != std::string::npos);

  TestClient other = connect_client(options.port);
  pa::JsonValue status;
  CHECK(comes_true([&] {
    status = parse_message(
        call(other, R"({"jsonrpc":"2.0","id":7,"method":"status"})"));
    return threads_have_frames(status);
  }));
  const pa::JsonObject& result = status.to_object()->get_object_throw("result");
  CHECK(result.get_string_throw("backend") == "switch");
  CHECK(result.get_string_throw("client") == "switch-test");
  CHECK(result.get_integer_throw("clients") == 2);
  CHECK(result.get_object_throw("lease").get_string_throw("owner") ==
        "switch-test");
  CHECK(result.get_string_throw("fidelity") == "latest");
  const pa::JsonArray& threads = result.get_array_throw("threads");
  CHECK(threads.size() == 2);
  if (threads.size() == 2) {
    const double now = result.get_double_throw("t_ms");
    for (const pa::JsonValue& thread : threads) {
      const pa::JsonObject& beat = *thread.to_object();
      CHECK(now - beat.get_double_throw("t_ms") < 500);
    }
    CHECK(threads[0].to_object()->get_string_throw("name") == "capture");
    CHECK(threads[1].to_object()->get_string_throw("name") == "server");
  }
  CHECK(result.get_object_throw("ring").get_integer_throw("capacity") == 8);

  const std::string submit_line =
      R"({"jsonrpc":"2.0","id":8,"method":"submit","params":{"batch_id":"x","commands":[]}})";
  const std::string refused = call(other, submit_line);
  CHECK(refused.find("-32004") != std::string::npos);
  CHECK(refused.find("input lease held by switch-test") != std::string::npos);
  const std::string acquire_refused = call(
      other,
      R"({"jsonrpc":"2.0","id":9,"method":"lease.acquire","params":{"owner":"pad"}})");
  CHECK(acquire_refused.find("-32004") != std::string::npos);

  const std::string released =
      call(client,
           R"({"jsonrpc":"2.0","id":3,"method":"lease.release","params":{}})");
  CHECK(released.find("\"released\":true") != std::string::npos);
  const std::string acquired = call(
      other,
      R"({"jsonrpc":"2.0","id":10,"method":"lease.acquire","params":{"owner":"pad","ttl_ms":5000}})");
  CHECK(acquired.find("\"owner\":\"pad\"") != std::string::npos);
  CHECK(call(other, submit_line).find("\"batch_id\":\"x\"") !=
        std::string::npos);
  CHECK(
      call(client, R"({"jsonrpc":"2.0","id":4,"method":"cancel","params":{}})")
          .find("held by pad") != std::string::npos);

  // Reads need no lease.
  const std::string subscribed = call(
      client,
      R"({"jsonrpc":"2.0","id":5,"method":"subscribe","params":{"probes":[{"id":"p","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest"}]}})");
  CHECK(subscribed.find("\"subscribed\":[\"p\"]") != std::string::npos);

  // The holder leaves: the lease is free again.
  other.socket.close();
  TestClient third = connect_client(options.port);
  CHECK(lease_comes_free(third));

  stop.store(true);
  serving.join();
}

// A submitted Home reaches the fake board as the Pro Controller's Home.
void check_home_press() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  ServerOptions options;
  options.port = 47976;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  TestClient client = connect_client(options.port);
  call(
      client,
      R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"home-test"}})");
  const std::string submitted = call(
      client,
      R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"h","commands":[{"press":["Home"],"hold_ms":40,"cooldown_ms":10}]}})");
  CHECK(submitted.find("\"batch_id\":\"h\"") != std::string::npos);
  CHECK(comes_true([&] {
    const std::vector<BoardCommand> commands = console.board.commands();
    return std::any_of(commands.begin(), commands.end(),
                       [](const BoardCommand& c) {
                         return c.message.buttons.button4 == 0x10;
                       });
  }));
  stop = true;
  serving.join();
}

// A run and a look, chained by cooldown 0, reach the fake board as the Pro
// Controller's sticks: B with the left stick up, then the right stick alone,
// then everything centred.
void check_stick_run() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  ServerOptions options;
  options.port = 47979;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  TestClient client = connect_client(options.port);
  call(
      client,
      R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"stick-test"}})");
  const std::string submitted = call(
      client,
      R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"run","commands":[{"press":["B"],"left_stick":[0,1],"hold_ms":60,"cooldown_ms":0},{"press":[],"right_stick":[-1,0],"hold_ms":40,"cooldown_ms":10}]}})");
  CHECK(submitted.find(R"("batch_id":"run")") != std::string::npos);
  const auto held_buttons = [&] {
    std::vector<ProButtons> held;
    for (const BoardCommand& command : console.board.commands()) {
      if (command.message.milliseconds > 0) {
        held.push_back(command.message.buttons);
      }
    }
    return held;
  };
  CHECK(comes_true([&] { return held_buttons().size() >= 3; }));
  sleep_ms(100);  // time for a fourth that must not come
  const std::vector<ProButtons> held = held_buttons();
  CHECK(held.size() == 3);
  if (held.size() == 3) {
    CHECK(held[0].button3 == 0x04 &&
          axes_are(held[0].left_joystick, 2048, 4095) &&
          axes_are(held[0].right_joystick, 2048, 2048));
    CHECK(held[1].button3 == 0 && axes_are(held[1].left_joystick, 2048, 2048) &&
          axes_are(held[1].right_joystick, 0, 2048));
    CHECK(axes_are(held[2].left_joystick, 2048, 2048) &&
          axes_are(held[2].right_joystick, 2048, 2048));
  }
  stop = true;
  serving.join();
}

// Two chained presses with cooldown_ms == 0 send no neutral command to the
// board between them, and still send the trailing 0 ms release at batch end.
void check_zero_cooldown_chain() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  ServerOptions options;
  options.port = 0;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  TestClient client = connect_client(server.port());
  call(
      client,
      R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"chain-test"}})");
  const std::string submitted = call(
      client,
      R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"chain","commands":[{"press":["B"],"hold_ms":60,"cooldown_ms":0},{"press":["B","Down"],"hold_ms":40,"cooldown_ms":0}]}})");
  CHECK(submitted.find(R"("batch_id":"chain")") != std::string::npos);
  CHECK(comes_true([&] { return console.board.commands().size() >= 3; }));
  sleep_ms(50);
  const std::vector<BoardCommand> commands = console.board.commands();
  CHECK(commands.size() == 3);
  if (commands.size() == 3) {
    CHECK(commands[0].message.milliseconds == 60 &&
          commands[0].message.buttons.button3 == 0x04 &&
          commands[0].message.buttons.button5 == 0);
    CHECK(commands[1].message.milliseconds == 40 &&
          commands[1].message.buttons.button3 == 0x04 &&
          commands[1].message.buttons.button5 == 0x01);
    CHECK(commands[2].message.milliseconds == 0 &&
          commands[2].message.buttons.button3 == 0 &&
          commands[2].message.buttons.button5 == 0);
  }
  stop = true;
  serving.join();
}

// The lines the client receives, up to and with the first that holds `needle`;
// all of them when none does within kPatience.
std::vector<std::string> read_until(TestClient& client,
                                    const std::string& needle) {
  std::vector<std::string> lines;
  const auto deadline = std::chrono::steady_clock::now() + kPatience;
  while (std::chrono::steady_clock::now() < deadline) {
    while (auto line = client.lines.next_line()) {
      lines.push_back(*line);
      if (line->find(needle) != std::string::npos) {
        return lines;
      }
    }
    if (poll_readable({&client.socket}, 10)[0]) {
      const auto data = client.socket.receive_some();
      if (!data) {
        break;
      }
      client.lines.append(*data);
    }
  }
  return lines;
}

double t_ms_of(const std::string& line) {
  return parse_message(line)
      .to_object()
      ->get_object_throw("params")
      .get_double_throw("t_ms");
}

// A clock that is wrong against `right`: another start, or another unit.
class WrongClock : public Clock {
 public:
  WrongClock(const Clock& right, double ahead_ms, double unit_ms)
      : right_(right), ahead_ms_(ahead_ms), unit_ms_(unit_ms) {}
  double now_ms() const override {
    return (right_.now_ms() + ahead_ms_) / unit_ms_;
  }

 private:
  const Clock& right_;
  double ahead_ms_;
  double unit_ms_;
};

// When a screen gave each picture, on the test's clock.
class ReadTimes {
 public:
  void add(double ms) {
    std::lock_guard<std::mutex> guard(lock_);
    ms_.push_back(ms);
  }
  // Picture `seq`, counted from 1 as SwitchBackend does.
  double of(std::int64_t seq) const {
    std::lock_guard<std::mutex> guard(lock_);
    return ms_.at(static_cast<std::size_t>(seq - 1));
  }

 private:
  mutable std::mutex lock_;
  std::vector<double> ms_;
};

// `screen`, noting when each picture came.
class TimedScreen : public FrameSource {
 public:
  TimedScreen(std::unique_ptr<FrameSource> screen, const Clock& clock,
              ReadTimes& times)
      : screen_(std::move(screen)), clock_(clock), times_(times) {}
  bool read(cv::Mat& frame) override {
    const bool came = screen_->read(frame);
    if (came) {
      times_.add(clock_.now_ms());
    }
    return came;
  }
  double frame_rate() const override { return screen_->frame_rate(); }
  void stop() override { screen_->stop(); }

 private:
  std::unique_ptr<FrameSource> screen_;
  const Clock& clock_;
  ReadTimes& times_;
};

struct ClockCheck {
  bool frame_fits = false;
  bool batch_end_fits = false;
};

// Whether a frame's t_ms and a batch end's lie between moments the test noted
// itself on `clock`, one that must come before and one that must come after.
// So a slow machine only widens the bounds. The backend and the server get
// their own clocks, to try wrong ones.
ClockCheck check_clocks(const Clock& clock, const Clock& backend_clock,
                        const Clock& server_clock, std::uint16_t port) {
  constexpr double kRoundingMs = 0.1;  // t_ms has one decimal on the wire
  constexpr double kBatchMs = 100;     // the batch's hold and cooldown
  test::FakeConsole console(clock);
  ReadTimes read_times;
  SwitchBackend backend(
      std::make_unique<TimedScreen>(
          console.board.screen(60, 0, cv::Size(64, 36)), clock, read_times),
      console.session, backend_clock, SwitchOptions{});
  // The frames start well before the server.
  sleep_ms(300);
  ServerOptions options;
  options.port = port;
  Server server(backend, options, server_clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  ClockCheck result;
  TestClient client = connect_client(options.port);
  call(
      client,
      R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"clock-test"}})");
  call(
      client,
      R"({"jsonrpc":"2.0","id":2,"method":"subscribe","params":{"probes":[{"id":"p","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"every"}]}})");
  const std::string frame_method = "\"method\":\"frame\"";
  const std::vector<std::string> frames = read_until(client, frame_method);
  const double frame_received_ms = clock.now_ms();
  const bool frame_came =
      !frames.empty() && frames.back().find(frame_method) != std::string::npos;
  CHECK(frame_came);
  if (frame_came) {
    const double t_ms = t_ms_of(frames.back());
    const std::int64_t seq = parse_message(frames.back())
                                 .to_object()
                                 ->get_object_throw("params")
                                 .get_integer_throw("seq");
    result.frame_fits = t_ms >= read_times.of(seq) - kRoundingMs &&
                        t_ms <= frame_received_ms + kRoundingMs;
  }

  const double submitted_ms = clock.now_ms();
  call(
      client,
      R"({"jsonrpc":"2.0","id":3,"method":"submit","params":{"batch_id":"b1","commands":[{"press":["A"],"hold_ms":50,"cooldown_ms":50}]}})");
  const std::string done_method = "\"batch_done\"";
  const std::vector<std::string> lines = read_until(client, done_method);
  const double done_received_ms = clock.now_ms();
  const bool done_came =
      !lines.empty() && lines.back().find(done_method) != std::string::npos;
  CHECK(done_came);
  if (done_came) {
    const double t_ms = t_ms_of(lines.back());
    result.batch_end_fits = t_ms >= submitted_ms + kBatchMs - kRoundingMs &&
                            t_ms <= done_received_ms + kRoundingMs;
  }
  stop.store(true);
  serving.join();
  return result;
}

// One clock: a frame's t_ms and a batch_done's compare, however long the board
// took to start before the server (console B, 2026-11-23: frames ran 524 ms
// ahead of batch ends). The wrong clocks show that the check sees one.
void check_one_clock() {
  const Clock clock;
  const ClockCheck right = check_clocks(clock, clock, clock, 47986);
  CHECK(right.frame_fits && right.batch_end_fits);

  constexpr double kHourMs = 3600000;  // longer than any stall
  const WrongClock behind(clock, -kHourMs, 1);
  const ClockCheck frames_behind = check_clocks(clock, behind, clock, 47987);
  CHECK(!frames_behind.frame_fits && frames_behind.batch_end_fits);

  const WrongClock seconds(clock, 0, 1000);
  const ClockCheck frames_in_seconds =
      check_clocks(clock, seconds, clock, 47988);
  CHECK(!frames_in_seconds.frame_fits && frames_in_seconds.batch_end_fits);

  const WrongClock hour_ahead(clock, kHourMs, 1);
  const ClockCheck ends_ahead = check_clocks(clock, clock, hour_ahead, 47989);
  CHECK(ends_ahead.frame_fits && !ends_ahead.batch_end_fits);
}

// A cancel drops what the board was already handed: the next press runs at
// once, not after the cancelled cooldown.
void check_cancel() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  ServerOptions options;
  options.port = 47978;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  TestClient client = connect_client(options.port);
  call(
      client,
      R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"cancel-test"}})");
  call(
      client,
      R"({"jsonrpc":"2.0","id":4,"method":"submit","params":{"batch_id":"b2","commands":[{"press":["A"],"hold_ms":50,"cooldown_ms":60000}]}})");
  double cooldown_end_ms = 0;
  CHECK(comes_true([&] {
    const std::vector<BoardCommand> commands = console.board.commands();
    if (commands.empty() ||
        commands.back().message.milliseconds < kLongHoldMs) {
      return false;
    }
    cooldown_end_ms = commands.back().end_ms;
    return clock.now_ms() > commands.back().start_ms;
  }));
  call(client, R"({"jsonrpc":"2.0","id":5,"method":"cancel","params":{}})");
  call(
      client,
      R"({"jsonrpc":"2.0","id":6,"method":"submit","params":{"batch_id":"b3","commands":[{"press":["Down"],"hold_ms":50,"cooldown_ms":0}]}})");
  // The only D-pad press of the test so far. Not cancelled, the cooldown would
  // have it start at cooldown_end_ms.
  double down_ms = cooldown_end_ms;
  CHECK(comes_true([&] {
    const std::vector<BoardCommand> commands = console.board.commands();
    const auto down = std::find_if(
        commands.begin(), commands.end(),
        [](const BoardCommand& c) { return c.message.buttons.button5 != 0; });
    if (down == commands.end()) {
      return false;
    }
    down_ms = down->start_ms;
    return true;
  }));
  CHECK(down_ms < cooldown_end_ms);

  // A cancel with `then` (v1.15): ZL held, then ZL with X in its place, with
  // no release between (the board's replace-on-next).
  call(
      client,
      R"({"jsonrpc":"2.0","id":7,"method":"submit","params":{"batch_id":"b4","commands":[{"press":["ZL"],"hold_ms":60000,"cooldown_ms":0}]}})");
  CHECK(comes_true([&] {
    const std::vector<BoardCommand> commands = console.board.commands();
    return !commands.empty() &&
           commands.back().message.milliseconds >= kLongHoldMs &&
           clock.now_ms() > commands.back().start_ms;
  }));
  call(
      client,
      R"({"jsonrpc":"2.0","id":8,"method":"cancel","params":{"then":{"batch_id":"b5","commands":[{"press":["ZL","X"],"hold_ms":160,"cooldown_ms":0}]}}})");
  const std::vector<std::string> replaced = read_until(client, "\"b5\"");
  CHECK(!replaced.empty());
  const auto holds_x = [](const BoardCommand& c) {
    return (c.message.buttons.button3 & 0x02) != 0;
  };
  std::vector<BoardCommand> held;
  CHECK(comes_true([&] {
    held = console.board.commands();
    return std::any_of(held.begin(), held.end(), holds_x);
  }));
  const auto x = std::find_if(held.begin(), held.end(), holds_x);
  CHECK(x != held.end() && x != held.begin());
  if (x != held.end() && x != held.begin()) {
    const BoardCommand& zl = *(x - 1);
    CHECK((zl.message.buttons.button5 & 0x80) != 0);
    CHECK((x->message.buttons.button5 & 0x80) != 0);
    // The ZL hold ended where ZL with X started: no state between.
    CHECK(std::abs(zl.end_ms - x->start_ms) < 1);
    CHECK(x->start_ms - zl.start_ms < kLongHoldMs);
  }

  stop.store(true);
  serving.join();
}

// The server takes the keep-awake keys the --keepawake-key flag does: a
// button, or RStickNudge (keep_awake.h); anything else stops it at the start.
// bdd5a03's server checked buttons only and refused the nudge on console B.
void check_keep_awake_keys() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  bool started = true;
  ServerOptions options;
  options.port = 47979;
  options.keepawake = KeepAwakeOptions{180000, "RStickNudge"};
  try {
    const Server server(backend, options, clock);
  } catch (const std::exception&) {
    started = false;
  }
  CHECK(started);
  bool refused = false;
  options.port = 47980;
  options.keepawake = KeepAwakeOptions{180000, "Q"};
  try {
    const Server server(backend, options, clock);
  } catch (const std::exception&) {
    refused = true;
  }
  CHECK(refused);
}

// How many board commands press A (byte 3's bit 3, beside X and Y).
int a_presses(const test::FakeConsole& console) {
  int presses = 0;
  for (const BoardCommand& command : console.board.commands()) {
    presses += (command.message.buttons.button3 & 0x08) != 0 ? 1 : 0;
  }
  return presses;
}

// keepawake.set (v1.26) from a second connection while another holds the
// lease: taken with no lease; the press waits for the lease to be free and the
// window, which starts at the set; seconds 0 turns it off again.
void check_keepawake_set() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  ServerOptions options;
  options.port = 47983;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  TestClient program = connect_client(options.port);
  CHECK(
      call(
          program,
          R"({"jsonrpc":"2.0","id":1,"method":"lease.acquire","params":{"owner":"program"}})")
          .find("\"owner\":\"program\"") != std::string::npos);
  TestClient holder = connect_client(options.port);
  const std::string set = call(
      holder,
      R"({"jsonrpc":"2.0","id":1,"method":"keepawake.set","params":{"seconds":1,"key":"A"}})");
  CHECK(set.find(R"("seconds":1)") != std::string::npos &&
        set.find(R"("key":"A")") != std::string::npos);
  sleep_ms(1300);
  CHECK(a_presses(console) == 0);  // the lease is held

  // Idle past the window once the lease is free: a press, and no second one
  // before the next window of 1 s.
  const double released_ms = clock.now_ms();
  call(program, R"({"jsonrpc":"2.0","id":2,"method":"lease.release"})");
  CHECK(comes_true([&] { return a_presses(console) >= 1; }));
  sleep_ms(500);  // time for a second press that must not come

  const std::string off = call(
      holder,
      R"({"jsonrpc":"2.0","id":2,"method":"keepawake.set","params":{"seconds":0,"key":"A"}})");
  CHECK(off.find(R"("seconds":0)") != std::string::npos);
  const std::string bad = call(
      holder,
      R"({"jsonrpc":"2.0","id":3,"method":"keepawake.set","params":{"seconds":1,"key":"Q"}})");
  CHECK(bad.find("-32602") != std::string::npos);
  const int presses = a_presses(console);
  CHECK(presses <= 1 + (clock.now_ms() - released_ms) / 1000);
  sleep_ms(1300);
  CHECK(a_presses(console) == presses);

  stop.store(true);
  serving.join();
}

// Whether the board's last command holds A.
bool board_holds_a(const test::FakeConsole& console) {
  const std::vector<BoardCommand> commands = console.board.commands();
  return !commands.empty() &&
         (commands.back().message.buttons.button3 & 0x08) != 0;
}

// Take Control over a tool (v1.28): padbridge holds the lease with a long
// hold of A; the person's `lease.acquire {take_over: true}` gets the lease at
// once, the hold is dropped and A released, and the tool's next input is
// refused naming the person. Without take_over the acquire is refused as
// before.
void check_take_over() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                        console.session, clock, SwitchOptions{});
  ServerOptions options;
  options.port = 47984;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  TestClient pad = connect_client(options.port);
  call(
      pad,
      R"({"jsonrpc":"2.0","id":1,"method":"lease.acquire","params":{"owner":"padbridge:me","ttl_ms":30000}})");
  call(
      pad,
      R"({"jsonrpc":"2.0","id":2,"method":"cancel","params":{"then":{"batch_id":"pad1","commands":[{"press":["A"],"hold_ms":60000,"cooldown_ms":0}]}}})");
  CHECK(comes_true([&] { return board_holds_a(console); }));

  TestClient hand = connect_client(options.port);
  CHECK(
      call(
          hand,
          R"({"jsonrpc":"2.0","id":1,"method":"lease.acquire","params":{"owner":"hub-manual:me"}})")
          .find("-32004") != std::string::npos);
  const std::string taken = call(
      hand,
      R"({"jsonrpc":"2.0","id":2,"method":"lease.acquire","params":{"owner":"hub-manual:me","ttl_ms":300000,"take_over":true}})");
  CHECK(taken.find(R"("owner":"hub-manual:me")") != std::string::npos);
  // What the board runs now: a release queued behind the hold does not count.
  CHECK(comes_true([&] { return !console.board.pressed_at(clock.now_ms()); }));

  const std::string refused = call(
      pad,
      R"({"jsonrpc":"2.0","id":3,"method":"cancel","params":{}})");
  CHECK(refused.find("input lease held by hub-manual:me") !=
        std::string::npos);
  CHECK(call(
            hand,
            R"({"jsonrpc":"2.0","id":3,"method":"submit","params":{"batch_id":"h1","commands":[{"press":["A"],"hold_ms":50,"cooldown_ms":50}]}})")
            .find(R"("batch_id":"h1")") != std::string::npos);

  stop.store(true);
  serving.join();
}

// The Switch backend with a board that never acks a cancel: every cancel
// throws as BoardSession::cancel_queued() does when its ack times out.
class BoardMissingCancels : public Backend {
 public:
  explicit BoardMissingCancels(SwitchBackend& inner) : inner_(inner) {}
  const BackendInfo& info() const override { return inner_.info(); }
  std::int64_t seq() const override { return inner_.seq(); }
  void set_keys(KeyMask mask) override { inner_.set_keys(mask); }
  std::int64_t step() override { return inner_.step(); }
  cv::Mat frame() override { return inner_.frame(); }
  std::int64_t load_state(const std::string& path) override {
    return inner_.load_state(path);
  }
  std::int64_t save_state(const std::string& path) override {
    return inner_.save_state(path);
  }
  void release() override { inner_.release(); }
  std::optional<FrameStamp> next_frame(double timeout_ms) override {
    return inner_.next_frame(timeout_ms);
  }
  void queue_keys(KeyMask mask, const Sticks& sticks, double ms) override {
    inner_.queue_keys(mask, sticks, ms);
  }
  void drop_queued_keys() override {
    throw BackendError("board: the cancel was not taken");
  }
  void replace_queued_keys() override {
    throw BackendError("board: the cancel was not taken");
  }

 private:
  SwitchBackend& inner_;
};

// A cancel the board does not take ends nothing: the holder's plain cancel,
// a cancel with `then`, a take-over and the holder disconnecting mid-hold
// all leave the daemon serving, and the next input still reaches the board.
void check_missed_cancel_keeps_serving() {
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend inner(console.board.screen(60, 0, cv::Size(64, 36)),
                      console.session, clock, SwitchOptions{});
  BoardMissingCancels backend(inner);
  ServerOptions options;
  options.port = 47985;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server.run(stop); });

  const std::string hold =
      R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"p1","commands":[{"press":["A"],"hold_ms":5000,"cooldown_ms":0}]}})";
  {
    TestClient pad = connect_client(options.port);
    call(pad, hold);
    sleep_ms(100);
    CHECK(call(pad, R"({"jsonrpc":"2.0","id":3,"method":"cancel","params":{}})")
              .find("released_seq") != std::string::npos);
    CHECK(
        call(
            pad,
            R"({"jsonrpc":"2.0","id":4,"method":"cancel","params":{"then":{"batch_id":"p2","commands":[{"press":["A"],"hold_ms":5000,"cooldown_ms":0}]}}})")
            .find("released_seq") != std::string::npos);
    TestClient hand = connect_client(options.port);
    CHECK(
        call(
            hand,
            R"({"jsonrpc":"2.0","id":1,"method":"lease.acquire","params":{"owner":"hand","take_over":true}})")
            .find(R"("owner":"hand")") != std::string::npos);
    call(hand, hold);
    sleep_ms(100);
    hand.socket.close();  // leaves holding the lease, mid-hold
  }

  TestClient next = connect_client(options.port);
  CHECK(lease_comes_free(next));
  const std::size_t before = console.board.commands().size();
  CHECK(call(
            next,
            R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"n1","commands":[{"press":["A"],"hold_ms":50,"cooldown_ms":50}]}})")
            .find(R"("batch_id":"n1")") != std::string::npos);
  CHECK(comes_true([&] { return console.board.commands().size() > before; }));

  stop.store(true);
  serving.join();
}

// Per-gap notifications under delivery "every" (v1.21), and absolute-time
// submit `start_at_t_ms` on the live backend.
void check_gap_notification_and_start_at() {
  // Part 1: deterministic live backend that jumps seq from 1 to 5 once the
  // client is subscribed, verifying the daemon emits `gap` before `frame`.
  {
    class JumpingBackend : public Backend {
     public:
      JumpingBackend() {
        info_.kind = "switch";
        info_.frame_rate = 60;
        info_.width = 4;
        info_.height = 4;
        info_.timing = Timing::kLive;
        info_.takes_input = false;
      }
      const BackendInfo& info() const override { return info_; }
      std::int64_t seq() const override { return seq_; }
      void set_keys(KeyMask) override {}
      std::int64_t step() override { return seq_; }
      cv::Mat frame() override {
        return cv::Mat(4, 4, CV_8UC3,
                       cv::Scalar::all(static_cast<double>(seq_ * 10)));
      }
      std::int64_t load_state(const std::string&) override { return seq_; }
      std::int64_t save_state(const std::string&) override { return seq_; }
      void release() override {}
      void push(std::int64_t seq, double t_ms) {
        std::lock_guard<std::mutex> guard(lock_);
        pending_.push_back(FrameStamp{seq, t_ms});
        ready_.notify_one();
      }
      std::optional<FrameStamp> next_frame(double timeout_ms) override {
        std::unique_lock<std::mutex> guard(lock_);
        if (!ready_.wait_for(
                guard,
                std::chrono::microseconds(
                    static_cast<std::int64_t>(timeout_ms * 1000.0)),
                [&] { return !pending_.empty(); })) {
          return std::nullopt;
        }
        const FrameStamp stamp = pending_.front();
        pending_.erase(pending_.begin());
        seq_ = stamp.seq;
        return stamp;
      }

     private:
      BackendInfo info_;
      std::mutex lock_;
      std::condition_variable ready_;
      std::vector<FrameStamp> pending_;
      std::int64_t seq_ = 0;
    };

    const Clock clock;
    JumpingBackend backend;
    ServerOptions options;
    options.port = 47981;
    Server server(backend, options, clock);
    std::atomic<bool> stop{false};
    std::thread serving([&] { server.run(stop); });

    TestClient client = connect_client(options.port);
    call(
        client,
        R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"gap-test"}})");
    call(
        client,
        R"({"jsonrpc":"2.0","id":2,"method":"subscribe","params":{"probes":[{"id":"p","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"every"}]}})");
    backend.push(1, 100.0);
    const auto first_lines = read_until(client, "\"method\":\"frame\"");
    CHECK(!first_lines.empty());
    backend.push(5, 166.7);
    const auto after_lines = read_until(client, "\"method\":\"frame\"");
    const auto gap_it = std::find_if(
        after_lines.begin(), after_lines.end(), [](const std::string& line) {
          return line.find("\"method\":\"gap\"") != std::string::npos;
        });
    CHECK(gap_it != after_lines.end());
    if (gap_it != after_lines.end()) {
      const pa::JsonValue msg = parse_message(*gap_it);
      const pa::JsonObject& params =
          msg.to_object()->get_object_throw("params");
      CHECK(params.get_integer_throw("from_seq") == 2);
      CHECK(params.get_integer_throw("to_seq") == 4);
      CHECK(params.get_double_throw("from_t_ms") == 100.0);
      CHECK(params.get_double_throw("to_t_ms") == 166.7);
    }
    stop.store(true);
    serving.join();
  }

  // Part 2: submit with start_at_t_ms waits until the requested daemon time.
  {
    const Clock clock;
    test::FakeConsole console(clock);
    SwitchBackend backend(console.board.screen(60, 0, cv::Size(64, 36)),
                          console.session, clock, SwitchOptions{});
    ServerOptions options;
    options.port = 47982;
    Server server(backend, options, clock);
    std::atomic<bool> stop{false};
    std::thread serving([&] { server.run(stop); });

    TestClient client = connect_client(options.port);
    call(
        client,
        R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"start-at-test"}})");
    const double target_ms = std::round(clock.now_ms() + 120.0);
    const std::string req =
        R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"timed","start_at_t_ms":)" +
        std::to_string(target_ms) +
        R"(,"commands":[{"press":["A"],"hold_ms":40,"cooldown_ms":10}]}})";
    call(client, req);
    const auto done_lines = read_until(client, "\"batch_done\"");
    CHECK(!done_lines.empty());
    const auto presses = [](const BoardCommand& c) {
      return c.message.buttons.button3 != 0;
    };
    std::vector<BoardCommand> commands;
    CHECK(comes_true([&] {
      commands = console.board.commands();
      return std::any_of(commands.begin(), commands.end(), presses);
    }));
    const auto press = std::find_if(commands.begin(), commands.end(), presses);
    CHECK(press != commands.end());
    if (press != commands.end()) {
      CHECK(press->start_ms >= target_ms - 1.0);
    }
    stop.store(true);
    serving.join();
  }
}

}  // namespace

int main() {
  init_sockets();
  check_key_mapping();
  check_stick_encoding();
  check_live_schedule();
  check_gaps_and_stalled_capture();
  check_failed_reads();
  check_video_replay();
  check_latency_harness();
  check_latency_harness_on_fake_switch();
  check_two_clients_and_the_lease();
  check_home_press();
  check_stick_run();
  check_zero_cooldown_chain();
  check_one_clock();
  check_cancel();
  check_keep_awake_keys();
  check_keepawake_set();
  check_take_over();
  check_missed_cancel_keeps_serving();
  check_gap_notification_and_start_at();
  return TEST_RESULT();
}
