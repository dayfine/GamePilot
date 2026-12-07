// Tests for hand-session recording: padbridge-shaped inputs.tsv
// (input_record.h), input-gated frame recording and disk caps (frame_stream.h),
// and end-to-end Server recording with keep-awake excluded.

#include "input_record.h"

#include <atomic>
#include <chrono>
#include <cstdio>
#include <opencv2/core.hpp>
#include <string>
#include <thread>
#include <vector>

#include "Common/Cpp/Filesystem/FileIO.h"
#include "Common/Cpp/Filesystem/Filesystem.h"
#include "backend.h"
#include "check.h"
#include "clock.h"
#include "frame_stream.h"
#include "net.h"
#include "rpc.h"
#include "run_history.h"
#include "server.h"

using namespace gamepilot;

namespace {

namespace fs = pa::Filesystem;

std::string temp_dir(const std::string& tag) {
  const std::string dir =
      std::string(GAMEPILOT_TEST_OUTPUT_DIR) + "/input_record_" + tag;
  fs::remove_all(dir);
  fs::create_directories(dir);
  return dir;
}

std::string read_file(const std::string& path) {
  std::string out;
  CHECK(pa::file_to_string(path, out));
  return out;
}

std::vector<std::string> split_lines(const std::string& text) {
  std::vector<std::string> lines;
  std::size_t start = 0;
  while (start < text.size()) {
    const std::size_t end = text.find('\n', start);
    if (end == std::string::npos) {
      lines.push_back(text.substr(start));
      break;
    }
    lines.push_back(text.substr(start, end - start));
    start = end + 1;
  }
  return lines;
}

// Minimal live backend for Server recording tests: produces 64x48 frames at
// ~60 Hz and accepts queued inputs.
class StubLiveBackend : public Backend {
 public:
  explicit StubLiveBackend(const Clock& clock) : clock_(clock) {
    info_.kind = "switch";
    info_.frame_rate = 60;
    info_.width = 64;
    info_.height = 48;
    info_.timing = Timing::kLive;
    info_.takes_input = true;
    frame_ = cv::Mat(48, 64, CV_8UC3, cv::Scalar(40, 80, 120));
  }

  const BackendInfo& info() const override { return info_; }
  std::int64_t seq() const override { return seq_; }
  void set_keys(KeyMask) override {}
  std::int64_t step() override { return ++seq_; }
  cv::Mat frame() override { return frame_; }
  std::int64_t load_state(const std::string&) override { return seq_; }
  std::int64_t save_state(const std::string&) override { return seq_; }
  void release() override {}
  void queue_keys(KeyMask, const Sticks&, double) override {}
  void drop_queued_keys() override {}
  void replace_queued_keys() override {}

  std::optional<FrameStamp> next_frame(double timeout_ms) override {
    const int sleep_ms =
        static_cast<int>(std::clamp(timeout_ms, 1.0, 10.0));
    std::this_thread::sleep_for(std::chrono::milliseconds(sleep_ms));
    seq_++;
    return FrameStamp{seq_, clock_.now_ms()};
  }

 private:
  const Clock& clock_;
  BackendInfo info_;
  cv::Mat frame_;
  std::int64_t seq_ = 0;
};

void send_line(Socket& socket, const std::string& json) {
  CHECK(socket.send_all(json + "\n"));
}

std::string read_line(Socket& socket, LineBuffer& buffer) {
  for (int i = 0; i < 400; i++) {
    if (auto line = buffer.next_line()) {
      return *line;
    }
    const auto readable = poll_readable({&socket}, 20);
    if (!readable[0]) {
      continue;
    }
    auto data = socket.receive_some();
    CHECK(data.has_value());
    buffer.append(*data);
  }
  CHECK(false);
  return {};
}

std::string read_until(Socket& socket, LineBuffer& buffer,
                       std::string_view needle) {
  for (int i = 0; i < 400; i++) {
    const std::string line = read_line(socket, buffer);
    if (line.find(needle) != std::string::npos) {
      return line;
    }
  }
  CHECK(false);
  return {};
}

void test_tsv_formatting() {
  CHECK(input_record_header(1796526549309LL) ==
        "# t_ms\tleft_x\tleft_y\tright_x\tright_y\tbuttons "
        "(unix start 1796526549309)\n");

  const KeyMask a_and_zl = button_mask("A") | button_mask("ZL");
  CHECK(button_names(0).empty());
  CHECK(button_names(a_and_zl) == "A,ZL");

  Sticks sticks;
  sticks.left = {-0.001, 1.0};
  sticks.right = {-0.5, 0.256};
  CHECK(input_record_line(1520.4, a_and_zl, sticks) ==
        "1520\t0.0\t1.0\t-0.5\t0.26\tA,ZL\n");
  CHECK(input_record_line(1610.0, 0, Sticks{}) ==
        "1610\t0.0\t0.0\t0.0\t0.0\t\n");
}

void test_input_record_lazy_and_dedup() {
  const std::string dir = temp_dir("unit");
  {
    InputRecord rec(dir, 1700000000000.0);

    // Neutral before any input creates no file.
    rec.record(10, 0, Sticks{});
    rec.release(20);
    CHECK(!fs::exists(dir + "/inputs.tsv"));
    CHECK(!rec.held());
    CHECK(rec.count() == 0);

    // Press A, then renew A (deduped), then tilt left stick, then release.
    const KeyMask a = button_mask("A");
    rec.record(100, a, Sticks{});
    rec.record(5100, a, Sticks{});  // padbridge 5 s renewal: unchanged
    CHECK(rec.held());
    CHECK(rec.count() == 1);

    Sticks up;
    up.left = {0.0, 1.0};
    rec.record(5200, a, up);
    rec.record(5300, a, up);  // repeated stick tilt: unchanged
    rec.release(5500);
    rec.release(5600);  // already neutral: unchanged
    CHECK(!rec.held());
    CHECK(rec.count() == 3);
  }

  const auto lines = split_lines(read_file(dir + "/inputs.tsv"));
  CHECK(lines.size() == 4);
  if (lines.size() == 4) {
    CHECK(lines[0] ==
          "# t_ms\tleft_x\tleft_y\tright_x\tright_y\tbuttons "
          "(unix start 1700000000000)");
    CHECK(lines[1] == "100\t0.0\t0.0\t0.0\t0.0\tA");
    CHECK(lines[2] == "5200\t0.0\t1.0\t0.0\t0.0\tA");
    CHECK(lines[3] == "5500\t0.0\t0.0\t0.0\t0.0\t");
  }
}

void test_frame_stream_gating_and_cap() {
  const std::string dir = temp_dir("frames");
  const cv::Mat img(48, 64, CV_8UC3, cv::Scalar(10, 20, 30));
  {
    FrameStream stream(StreamOptions{});
    RecordOptions opts;
    opts.dir = dir + "/frames";
    opts.every_ms = 100;
    opts.width = 640;
    opts.clock_zero_unix_ms = 1700000000000.0;
    opts.max_bytes = 2500;  // tiny cap: allows 1-2 JPEGs, then caps out
    opts.active = false;    // starts paused (on-input mode)
    stream.record_to(opts);

    // While paused, wants_frame is false and frames/ is not even created.
    CHECK(!stream.recording_active());
    CHECK(!stream.wants_frame(1, 0));
    CHECK(!stream.wants_frame(2, 500));
    CHECK(!fs::exists(dir + "/frames"));

    // Activate: frames are recorded until the cap is hit.
    stream.set_recording_active(true);
    CHECK(stream.recording_active());
    for (int i = 0; i < 100; i++) {
      const double t = 1000.0 + i * 200.0;
      if (stream.wants_frame(i + 10, t)) {
        stream.offer(img, i + 10, t);
      }
      std::this_thread::sleep_for(std::chrono::milliseconds(20));
      if (stream.record_capped()) {
        break;
      }
    }
    CHECK(stream.record_capped());
    CHECK(!stream.recording_active());
    CHECK(!stream.wants_frame(999, 999999.0));
  }
  const auto lines = split_lines(read_file(dir + "/frames/index.jsonl"));
  CHECK(!lines.empty() && lines.size() <= 4);
}

void test_server_on_input_recording_and_keepawake() {
  const std::string dir = temp_dir("server");
  const Clock clock;
  StubLiveBackend backend(clock);

  ServerOptions opts;
  opts.port = 0;
  opts.run_folder = dir;
  opts.checkpoint = "manual-test";
  opts.record = RecordMode::kOnInput;
  opts.record_max_bytes = 50LL * 1024 * 1024;
  opts.record_input_tail_ms = 80;
  opts.keepawake = KeepAwakeOptions{/*idle_ms=*/40, /*key=*/"B"};

  {
    Server server(backend, opts, clock);
    std::atomic<bool> stop{false};
    std::thread loop([&] { server.run(stop); });

    // Wait long enough for keep-awake to fire while idle: no inputs.tsv and no
    // frames/ should be written.
    std::this_thread::sleep_for(std::chrono::milliseconds(120));
    CHECK(!fs::exists(dir + "/inputs.tsv"));
    CHECK(!fs::exists(dir + "/frames/index.jsonl"));

    // Connect as a hand-driving client: acquire lease, tap A (waiting for
    // batch_done so it finishes even if a keep-awake press was ahead of it),
    // hold left stick with cancel+then + renewal, then plain cancel.
    Socket client = connect_local(server.port());
    LineBuffer buf;
    send_line(client,
              R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"padbridge"}})");
    (void)read_until(client, buf, "\"id\":1");
    send_line(client,
              R"({"jsonrpc":"2.0","id":2,"method":"lease.acquire","params":{"owner":"padbridge:test","ttl_ms":30000}})");
    (void)read_until(client, buf, "\"id\":2");
    send_line(client,
              R"({"jsonrpc":"2.0","id":3,"method":"submit","params":{"batch_id":"b1","commands":[{"press":["A"],"hold_ms":40,"cooldown_ms":30}]}})");
    (void)read_until(client, buf, "\"batch_id\":\"b1\"");
    (void)read_until(client, buf, "\"method\":\"batch_done\"");

    // padbridge-style hold + renewal of the same state + release.
    send_line(client,
              R"({"jsonrpc":"2.0","id":4,"method":"cancel","params":{"then":{"batch_id":"p1","commands":[{"press":["B"],"left_stick":[0,1],"hold_ms":5000,"cooldown_ms":0}]}}})");
    (void)read_until(client, buf, "\"id\":4");
    std::this_thread::sleep_for(std::chrono::milliseconds(50));
    send_line(client,
              R"({"jsonrpc":"2.0","id":5,"method":"cancel","params":{"then":{"batch_id":"p2","commands":[{"press":["B"],"left_stick":[0,1],"hold_ms":5000,"cooldown_ms":0}]}}})");
    (void)read_until(client, buf, "\"id\":5");
    std::this_thread::sleep_for(std::chrono::milliseconds(50));
    send_line(client, R"({"jsonrpc":"2.0","id":6,"method":"cancel","params":{}})");
    (void)read_until(client, buf, "\"id\":6");
    send_line(client,
              R"({"jsonrpc":"2.0","id":7,"method":"lease.release","params":{}})");
    (void)read_until(client, buf, "\"id\":7");
    client.close();

    std::this_thread::sleep_for(std::chrono::milliseconds(100));
    stop.store(true);
    loop.join();
  }

  // Frames were recorded while driving.
  CHECK(fs::exists(dir + "/frames/index.jsonl"));
  CHECK(fs::exists(dir + "/frames/000001.jpg"));

  // inputs.tsv has: header, A press, A release, B+left_stick press (renewal
  // collapsed), release. No keep-awake B press before client connected.
  const auto lines = split_lines(read_file(dir + "/inputs.tsv"));
  CHECK(lines.size() == 5);
  if (lines.size() == 5) {
    CHECK(lines[0].starts_with(
        "# t_ms\tleft_x\tleft_y\tright_x\tright_y\tbuttons (unix start "));
    CHECK(lines[1].ends_with("\t0.0\t0.0\t0.0\t0.0\tA"));
    CHECK(lines[2].ends_with("\t0.0\t0.0\t0.0\t0.0\t"));
    CHECK(lines[3].ends_with("\t0.0\t1.0\t0.0\t0.0\tB"));
    CHECK(lines[4].ends_with("\t0.0\t0.0\t0.0\t0.0\t"));
  } else {
    for (std::size_t i = 0; i < lines.size(); i++) {
      std::fprintf(stderr, "inputs.tsv[%zu]: %s\n", i, lines[i].c_str());
    }
  }
}

void test_server_always_record_skips_inputs_tsv() {
  const std::string dir = temp_dir("always");
  const Clock clock;
  StubLiveBackend backend(clock);

  ServerOptions opts;
  opts.port = 0;
  opts.run_folder = dir;
  opts.checkpoint = "program-test";
  opts.record = RecordMode::kAlways;

  {
    Server server(backend, opts, clock);
    std::atomic<bool> stop{false};
    std::thread loop([&] { server.run(stop); });

    Socket client = connect_local(server.port());
    LineBuffer buf;
    send_line(client,
              R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"program"}})");
    (void)read_until(client, buf, "\"id\":1");
    send_line(client,
              R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"b1","commands":[{"press":["A"],"hold_ms":30,"cooldown_ms":20}]}})");
    (void)read_until(client, buf, "\"batch_id\":\"b1\"");
    (void)read_until(client, buf, "\"method\":\"batch_done\"");
    client.close();

    stop.store(true);
    loop.join();
  }
  CHECK(!fs::exists(dir + "/inputs.tsv"));
}

std::int64_t parse_t_ms(const std::string& line) {
  const std::size_t tab = line.find('\t');
  CHECK(tab != std::string::npos);
  return std::stoll(line.substr(0, tab));
}

// Drive by Hand sends 100 ms stick taps with cooldown_ms: 0. Each tap must
// emit its neutral release row at the end of the 100 ms hold, not wait until
// the next input arrives after a long gap.
void test_server_stick_tap_followed_by_gap() {
  const std::string dir = temp_dir("stick_tap");
  const Clock clock;
  StubLiveBackend backend(clock);

  ServerOptions opts;
  opts.port = 0;
  opts.run_folder = dir;
  opts.checkpoint = "manual-test";
  opts.record = RecordMode::kOnInput;
  opts.record_max_bytes = 50LL * 1024 * 1024;

  {
    Server server(backend, opts, clock);
    std::atomic<bool> stop{false};
    std::thread loop([&] { server.run(stop); });

    Socket client = connect_local(server.port());
    LineBuffer buf;
    send_line(client,
              R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,"client":"hub-manual"}})");
    (void)read_until(client, buf, "\"id\":1");
    send_line(client,
              R"({"jsonrpc":"2.0","id":2,"method":"lease.acquire","params":{"owner":"hub-manual:test","ttl_ms":30000,"take_over":true}})");
    (void)read_until(client, buf, "\"id\":2");

    // First 100 ms left-stick tap with cooldown_ms: 0.
    send_line(client,
              R"({"jsonrpc":"2.0","id":3,"method":"submit","params":{"batch_id":"s1","commands":[{"press":[],"left_stick":[-1,0],"hold_ms":100,"cooldown_ms":0}]}})");
    (void)read_until(client, buf, "\"batch_id\":\"s1\"");
    (void)read_until(client, buf, "\"method\":\"batch_done\"");

    // Long gap with no input.
    std::this_thread::sleep_for(std::chrono::milliseconds(400));

    // Second 100 ms right-stick tap with cooldown_ms: 0.
    send_line(client,
              R"({"jsonrpc":"2.0","id":4,"method":"submit","params":{"batch_id":"s2","commands":[{"press":[],"right_stick":[0,-1],"hold_ms":100,"cooldown_ms":0}]}})");
    (void)read_until(client, buf, "\"batch_id\":\"s2\"");
    (void)read_until(client, buf, "\"method\":\"batch_done\"");
    std::this_thread::sleep_for(std::chrono::milliseconds(30));
    client.close();

    stop.store(true);
    loop.join();
  }

  const auto lines = split_lines(read_file(dir + "/inputs.tsv"));
  CHECK(lines.size() == 5);
  if (lines.size() == 5) {
    CHECK(lines[1].ends_with("\t-1.0\t0.0\t0.0\t0.0\t"));
    CHECK(lines[2].ends_with("\t0.0\t0.0\t0.0\t0.0\t"));
    CHECK(lines[3].ends_with("\t0.0\t0.0\t0.0\t-1.0\t"));
    CHECK(lines[4].ends_with("\t0.0\t0.0\t0.0\t0.0\t"));

    const std::int64_t t1 = parse_t_ms(lines[1]);
    const std::int64_t t2 = parse_t_ms(lines[2]);
    const std::int64_t t3 = parse_t_ms(lines[3]);
    const std::int64_t t4 = parse_t_ms(lines[4]);
    CHECK(t2 - t1 >= 80 && t2 - t1 <= 250);
    CHECK(t3 - t2 >= 300);
    CHECK(t4 - t3 >= 80 && t4 - t3 <= 250);
  } else {
    for (std::size_t i = 0; i < lines.size(); i++) {
      std::fprintf(stderr, "stick_tap inputs.tsv[%zu]: %s\n", i,
                   lines[i].c_str());
    }
  }
}

void test_servable_inputs_tsv() {
  CHECK(servable_run_file("inputs.tsv"));
  CHECK(run_file_type("inputs.tsv") ==
        "text/tab-separated-values; charset=utf-8");
}

}  // namespace

int main() {
  init_sockets();
  test_tsv_formatting();
  test_input_record_lazy_and_dedup();
  test_frame_stream_gating_and_cap();
  test_server_on_input_recording_and_keepawake();
  test_server_always_record_skips_inputs_tsv();
  test_server_stick_tap_followed_by_gap();
  test_servable_inputs_tsv();
  return TEST_RESULT();
}
