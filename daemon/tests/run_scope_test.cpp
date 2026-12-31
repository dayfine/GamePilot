// Runs attached by hello on a daemon that serves many (v1.29, protocol/v1
// "Run records"): a Server on a stub live backend, with a session log, one
// tool connection and run connections, each check reading the files written.

#include <atomic>
#include <chrono>
#include <string>
#include <thread>
#include <vector>

#include "Common/Cpp/Filesystem/FileIO.h"
#include "Common/Cpp/Filesystem/Filesystem.h"
#include "check.h"
#include "comes_true.h"
#include "net.h"
#include "server.h"
#include "stub_live_backend.h"
#include "watch_registry.h"

using namespace gamepilot;
using gamepilot::test::comes_true;
using gamepilot::test::read_until;
using gamepilot::test::send_line;
using gamepilot::test::StubLiveBackend;

namespace {

namespace fs = pa::Filesystem;

std::string temp_dir(const std::string& tag) {
  const std::string dir =
      std::string(GAMEPILOT_TEST_OUTPUT_DIR) + "/run_scope_" + tag;
  fs::remove_all(dir);
  fs::create_directories(dir);
  return dir;
}

std::vector<std::string> lines_of(const std::string& path) {
  std::string text;
  std::vector<std::string> lines;
  if (!pa::file_to_string(path, text)) {
    return lines;
  }
  std::size_t start = 0;
  while (start < text.size()) {
    const std::size_t end = text.find('\n', start);
    lines.push_back(text.substr(start, end - start));
    start = end == std::string::npos ? text.size() : end + 1;
  }
  return lines;
}

bool has(const std::string& line, std::string_view part) {
  return line.find(part) != std::string::npos;
}

std::string run_hello(int id, const std::string& folder) {
  return R"({"jsonrpc":"2.0","id":)" + std::to_string(id) +
         R"(,"method":"hello","params":{"protocol":1,"client":"gamepilot run",)"
         R"("run":{"folder":")" +
         folder + R"(","checkpoint":"02.31","record":"frames"}}})";
}

constexpr const char* kToolHello =
    R"({"jsonrpc":"2.0","id":1,"method":"hello","params":{"protocol":1,)"
    R"("client":"gamepilot ctl"}})";
constexpr const char* kSubscribe =
    R"({"jsonrpc":"2.0","id":2,"method":"subscribe","params":{"probes":[)"
    R"({"id":"p","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,)"
    R"("h":1},"delivery":"latest"}]}})";

// A Server with a session log in `dir`, served on a thread while `body` runs.
template <typename Body>
void serve(const std::string& dir, Body body) {
  const Clock clock;
  StubLiveBackend backend(clock);
  ServerOptions options;
  options.port = 0;
  options.log_path = dir + "/session.jsonl";
  options.session_log = true;
  Server server(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread loop([&] { server.run(stop); });
  body(server.port());
  std::this_thread::sleep_for(std::chrono::milliseconds(100));
  stop.store(true);
  loop.join();
}

// The run's lines (its connection's and none other's) go to its folder, with
// its frames, notes and recorded frames; the session log keeps the tool's
// lines and no frame.
void check_run_routed() {
  const std::string dir = temp_dir("routed");
  const std::string folder = dir + "/run1";
  serve(dir, [&](std::uint16_t port) {
    Socket tool = connect_local(port);
    LineBuffer tool_lines;
    send_line(tool, kToolHello);
    (void)read_until(tool, tool_lines, "\"id\":1");
    send_line(tool, kSubscribe);
    (void)read_until(tool, tool_lines, "\"method\":\"frame\"");
    Socket run = connect_local(port);
    LineBuffer run_lines;
    send_line(run, run_hello(1, folder));
    (void)read_until(run, run_lines, "\"id\":1");
    send_line(run, kSubscribe);
    (void)read_until(run, run_lines, "\"method\":\"frame\"");
    std::this_thread::sleep_for(std::chrono::milliseconds(1200));
    run.close();
    std::this_thread::sleep_for(std::chrono::milliseconds(100));
  });
  const auto run_log = lines_of(folder + "/wire.jsonl");
  CHECK(!run_log.empty() && has(run_log[0], "\"method\":\"hello\"") &&
        has(run_log[0], "\"conn\":2"));
  bool frames = false;
  for (const std::string& line : run_log) {
    CHECK(has(line, "\"conn\":2") || has(line, "\"dir\":\"daemon\""));
    frames = frames || has(line, "\"method\":\"frame\"");
  }
  CHECK(frames);
  const auto session_log = lines_of(dir + "/session.jsonl");
  CHECK(!session_log.empty());
  for (const std::string& line : session_log) {
    CHECK(!has(line, "\"conn\":2"));
    CHECK(!has(line, "\"method\":\"frame\""));
  }
  CHECK(fs::exists(folder + "/daemon.json"));
  CHECK(fs::exists(folder + "/frames/index.jsonl"));
}

// A second run while one is attached is refused, naming its connection; once
// that one closes, the next run attaches.
void check_one_run_at_a_time() {
  const std::string dir = temp_dir("one");
  serve(dir, [&](std::uint16_t port) {
    Socket first = connect_local(port);
    LineBuffer first_lines;
    send_line(first, run_hello(1, dir + "/a"));
    (void)read_until(first, first_lines, "\"id\":1");
    Socket second = connect_local(port);
    LineBuffer second_lines;
    send_line(second, run_hello(1, dir + "/b"));
    const std::string refused = read_until(second, second_lines, "\"id\":1");
    CHECK(has(refused, "-32602") &&
          has(refused, "a run is attached on connection 1"));
    first.close();
    std::this_thread::sleep_for(std::chrono::milliseconds(100));
    send_line(second, run_hello(2, dir + "/b"));
    CHECK(has(read_until(second, second_lines, "\"id\":2"), "\"result\""));
  });
  CHECK(fs::exists(dir + "/b/wire.jsonl"));
}

// viewport.set moves the picture for the hellos that follow.
void check_viewport_set() {
  const std::string dir = temp_dir("viewport");
  serve(dir, [&](std::uint16_t port) {
    Socket tool = connect_local(port);
    LineBuffer lines;
    send_line(tool,
              R"({"jsonrpc":"2.0","id":1,"method":"viewport.set",)"
              R"("params":{"viewport":"native"}})");
    CHECK(has(read_until(tool, lines, "\"id\":1"), "\"width\":1920"));
    send_line(tool, kToolHello);
    CHECK(has(read_until(tool, lines, "\"id\":1"), "\"width\":1920"));
    send_line(tool,
              R"({"jsonrpc":"2.0","id":3,"method":"viewport.set",)"
              R"("params":{"viewport":"sideways"}})");
    CHECK(has(read_until(tool, lines, "\"id\":3"), "-32602"));
  });
}

// A boxes note on a daemon with no watch page is dropped: no answer, no wire
// log line, and the request after it is served.
void check_boxes_without_a_page() {
  const std::string dir = temp_dir("boxes");
  const std::string folder = dir + "/run1";
  serve(dir, [&](std::uint16_t port) {
    Socket run = connect_local(port);
    LineBuffer lines;
    send_line(run, run_hello(1, folder));
    CHECK(has(read_until(run, lines, "\"id\":1"),
              R"("watch_notes":["boxes"])"));
    send_line(run,
              R"({"jsonrpc":"2.0","method":"watch.boxes","params":)"
              R"({"hold_ms":600,"items":[]}})");
    send_line(run, R"({"jsonrpc":"2.0","id":2,"method":"status","params":{}})");
    CHECK(has(read_until(run, lines, "\"id\":"), "\"id\":2"));
  });
  const auto log = lines_of(folder + "/wire.jsonl");
  CHECK(!log.empty());
  for (const std::string& line : log) {
    CHECK(!has(line, "watch.boxes"));
  }
}

// A session daemon's watch registry entry (.watch/<pid>.json) follows attached
// runs as they start and resets to the idle entry when they disconnect.
void check_registry_updates_with_run() {
  const std::string dir = temp_dir("registry");
  const std::string reg = dir + "/watch";
  const std::string idle_folder = dir + "/manual-a";
  const std::string run_folder = dir + "/2026-12-31-02.31-1";
  const Clock clock;
  StubLiveBackend backend(clock);
  ServerOptions options;
  options.port = 0;
  options.watch = WatchOptions{"127.0.0.1", 0, "tok"};
  options.registry = reg;
  options.run_folder = idle_folder;
  options.checkpoint = "manual-a";
  {
    Server server(backend, options, clock);
    std::atomic<bool> stop{false};
    std::thread loop([&] { server.run(stop); });

    const auto initial = live_entries(reg);
    CHECK(initial.size() == 1);
    CHECK(initial[0].backend == "switch");
    CHECK(initial[0].port == server.watch_port());
    CHECK(initial[0].run_folder == idle_folder);
    CHECK(initial[0].checkpoint == "manual-a");
    const std::int64_t initial_started_ms = initial[0].started_ms;

    {
      Socket run = connect_local(server.port());
      LineBuffer lines;
      send_line(run, run_hello(1, run_folder));
      CHECK(has(read_until(run, lines, "\"id\":1"), "\"result\""));

      CHECK(comes_true([&] {
        const auto entries = live_entries(reg);
        return entries.size() == 1 && entries[0].run_folder == run_folder &&
               entries[0].checkpoint == "02.31" &&
               entries[0].started_ms >= initial_started_ms;
      }));
    }

    CHECK(comes_true([&] {
      const auto entries = live_entries(reg);
      return entries.size() == 1 && entries[0].run_folder == idle_folder &&
             entries[0].checkpoint == "manual-a" &&
             entries[0].started_ms == initial_started_ms;
    }));

    stop.store(true);
    loop.join();
  }
  CHECK(live_entries(reg).empty());
}

}  // namespace

int main() {
  init_sockets();
  check_run_routed();
  check_one_run_at_a_time();
  check_viewport_set();
  check_boxes_without_a_page();
  check_registry_updates_with_run();
  return TEST_RESULT();
}
