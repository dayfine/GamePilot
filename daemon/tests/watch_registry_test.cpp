// The watch registry and the hub: an entry is written while its daemon lives
// and removed after; readers skip stale entries (dead pid), other files and
// a missing folder; the hub's list keeps run folder paths off the network;
// a hub asked for port 0 gets a free one. A checkpoint series' record
// (watch_series.h) makes its runs one entry, with a page that follows the
// run going.

#include "watch_registry.h"

#include <functional>
#include <string>
#include <string_view>
#include <vector>

#include "Common/Cpp/Filesystem/FileIO.h"
#include "Common/Cpp/Filesystem/Filesystem.h"
#include "check.h"
#include "net.h"
#include "page_assets.h"
#include "watch_assets.h"
#include "watch_hub.h"
#include "watch_series.h"
#include "watch_server.h"

using namespace gamepilot;
namespace pa = PokemonAutomation;
namespace fs = pa::Filesystem;

namespace {

const std::string kDir =
    std::string(GAMEPILOT_TEST_OUTPUT_DIR) + "/watch_registry";

RegistryEntry entry(std::int64_t pid, const std::string& checkpoint,
                    std::int64_t started_ms = unix_now_ms()) {
  return RegistryEntry{pid,
                       47950,
                       "127.0.0.1",
                       "mgba",
                       "/runs/2026-11-23-" + checkpoint + "-testing-1",
                       checkpoint,
                       started_ms};
}

void check_entry_json() {
  const RegistryEntry written = entry(4242, "mg-02", 1795435200000);
  const auto read = parse_registry_entry(registry_entry_json(written));
  CHECK(read && read->pid == 4242 && read->port == 47950 &&
        read->listen == "127.0.0.1" && read->backend == "mgba" &&
        read->run_folder == written.run_folder && read->checkpoint == "mg-02" &&
        read->started_ms == 1795435200000);
  // Our own runs write no name or source; a view-only source writes both.
  CHECK(registry_entry_json(written).find("\"name\"") == std::string::npos);
  CHECK(read && read->name.empty() && read->source.empty());
  RegistryEntry view = written;
  view.name = "pacc-maxlair-A";
  view.source = "pacc-window";
  const auto viewed = parse_registry_entry(registry_entry_json(view));
  CHECK(viewed && viewed->name == "pacc-maxlair-A" &&
        viewed->source == "pacc-window");
  for (const char* bad :
       {"", "not json", "[1]", "{\"port\":47950}", "{\"pid\":1}",
        "{\"pid\":1,\"port\":0}", "{\"pid\":0,\"port\":47950}",
        "{\"pid\":1,\"port\":70000}"}) {
    CHECK(!parse_registry_entry(bad));
  }
}

void check_entry_file() {
  fs::remove_all(kDir);
  CHECK(live_entries(kDir).empty());  // no folder yet
  std::string path;
  {
    const RegistryEntry own = entry(own_pid(), "mg-01");
    const RegistryFile file(kDir, own);
    path = file.path();
    CHECK(fs::exists(path));
    // One JSON line as it is: no BOM, no CR (other readers parse it too).
    CHECK(fs::file_size(path) == registry_entry_json(own).size() + 1);
    CHECK(path.ends_with("/" + std::to_string(own_pid()) + ".json"));
    const auto live = live_entries(kDir);
    CHECK(live.size() == 1 && live[0].pid == own_pid() &&
          live[0].checkpoint == "mg-01");
  }
  CHECK(!fs::exists(path));
  CHECK(live_entries(kDir).empty());
}

void check_stale_entries() {
  fs::remove_all(kDir);
  fs::create_directories(kDir);
  constexpr std::int64_t kDead = 999999001;  // no such process
  CHECK(process_alive(own_pid()));
  CHECK(!process_alive(kDead));
  CHECK(!process_alive(0));
  const auto own_start = process_start_ms(own_pid());
  CHECK(own_start.has_value() && *own_start <= unix_now_ms());
  CHECK(!process_start_ms(kDead).has_value());
  CHECK(!process_start_ms(0).has_value());
  CHECK(process_alive_since(own_pid(), unix_now_ms()));
  CHECK(process_alive_since(own_pid(), 0));
  // A record written before this process started belongs to a dead predecessor
  // whose pid was recycled.
  const std::int64_t stale_ms = *own_start - 60000;
  CHECK(!process_alive_since(own_pid(), stale_ms));
  CHECK(!process_alive_since(kDead, unix_now_ms()));
  pa::string_to_file(kDir + "/" + std::to_string(kDead) + ".json",
                     registry_entry_json(entry(kDead, "mg-03")));
  pa::string_to_file(kDir + "/recycled.json",
                     registry_entry_json(entry(own_pid(), "mg-old", stale_ms)));
  pa::string_to_file(kDir + "/junk.json", "{");
  pa::string_to_file(kDir + "/notes.txt",
                     registry_entry_json(entry(own_pid(), "mg-09")));
  // Dead pids too: low pids like 5 and 7 are kernel threads on Linux.
  pa::string_to_file(kDir + "/1.json",
                     registry_entry_json(entry(kDead + 7, "b")));
  pa::string_to_file(kDir + "/2.json",
                     registry_entry_json(entry(kDead + 5, "a")));
  const RegistryFile own(kDir, entry(own_pid(), "mg-04"));

  const auto live = live_entries(kDir);
  CHECK(live.size() == 1 && live[0].checkpoint == "mg-04");

  // In pid order; `alive` decides what is stale.
  const auto all =
      live_entries(kDir, [](std::int64_t, std::int64_t) { return true; });
  CHECK(all.size() == 5 && all[0].pid == own_pid() && all[1].pid == own_pid() &&
        all[2].pid == kDead && all[3].pid == kDead + 5 &&
        all[4].pid == kDead + 7);
}

void check_hub() {
  const std::string json = hub_runs_json({entry(12, "mg-05")});
  CHECK(json.find("\"run\":\"2026-11-23-mg-05-testing-1\"") !=
        std::string::npos);
  CHECK(json.find("/runs/") == std::string::npos);
  CHECK(json.find("\"port\":47950") != std::string::npos);
  CHECK(hub_runs_json({}) == "[]");
  RegistryEntry no_folder = entry(12, "mg-05");
  no_folder.run_folder.clear();
  CHECK(hub_run_name(no_folder) == "pid-12");

  // Newest first, keyed by the header; CRLF and a missing last field are fine.
  const std::string recent = hub_recent_json(
      "time\trun\tresult\r\nt1\tr1\tpass\r\nt2\tr2\tfail\r\nt3\tr3\n", 2);
  CHECK(recent ==
        "[{\"run\":\"r3\",\"time\":\"t3\"},"
        "{\"result\":\"fail\",\"run\":\"r2\",\"time\":\"t2\"}]");
  CHECK(hub_recent_json("", 2) == "[]");
  CHECK(hub_recent_json("time\trun\n", 2) == "[]");

  const WatchHub hub(HubOptions{"127.0.0.1", 0, kDir, "", ""});
  CHECK(hub.port() != 0);
  bool taken = false;
  try {
    const WatchHub second(HubOptions{"127.0.0.1", hub.port(), kDir, "", ""});
  } catch (const std::runtime_error&) {
    taken = true;
  }
  CHECK(taken);
}

// The hub and a run's page, served in turns until `want` came or the hub
// closed the connection.
std::string through_hub(WatchHub& hub, WatchServer& run, Socket& client,
                        const std::string& want) {
  std::string received;
  for (int round = 0; round < 100 && received.find(want) == std::string::npos;
       round++) {
    hub.serve_once(5);
    run.serve(poll_readable(run.sockets(), 5));
    if (poll_readable({&client}, 5)[0]) {
      const auto data = client.receive_some();
      if (!data) {
        break;
      }
      received += *data;
    }
  }
  return received;
}

std::string hub_request(WatchHub& hub, WatchServer& run,
                        const std::string& head, const std::string& want) {
  Socket client = connect_local(hub.port());
  client.send_all(head);
  return through_hub(hub, run, client, want);
}

// Each script and style `page` loads, served under `base` with its type
// (`get` asks the hub for a path, until the text it is given).
void check_assets(const std::function<std::string(const std::string&,
                                                  const std::string&)>& get,
                  const std::string& base, std::string_view page) {
  const std::vector<std::string> assets = test::page_assets(page);
  CHECK(assets.size() > 2);
  for (const std::string& name : assets) {
    const auto asset = watch_asset(name);
    CHECK(asset && asset->type == test::asset_type(name));
    if (!asset) {
      continue;
    }
    const std::string reply =
        get(base + name,
            std::string(asset->bytes.substr(asset->bytes.size() - 32)));
    CHECK(reply.starts_with("HTTP/1.1 200 OK"));
    CHECK(reply.find("Content-Type: " + std::string(asset->type) + "\r\n") !=
          std::string::npos);
    CHECK(reply.ends_with(asset->bytes));
  }
}

// A run's page under /runs/NAME/: the page with its token for this machine,
// its scripts and styles (and the hub's at /), Stop, the event stream as it
// comes, and /live's redirects.
void check_hub_pass_through() {
  fs::remove_all(kDir);
  int stops = 0;
  WatchServer run(WatchOptions{"127.0.0.1", 0, "t0"},
                  WatchHooks{[] { return WatchFrame{"image/png", "P"}; },
                             [&stops] {
                               stops++;
                               return true;
                             }});
  RegistryEntry own = entry(own_pid(), "mg-07");
  own.port = run.port();
  const RegistryFile file(kDir, own);
  WatchHub hub(HubOptions{"127.0.0.1", 0, kDir, "", ""});
  const std::string base = "/runs/2026-11-23-mg-07-testing-1/";

  const std::string page =
      hub_request(hub, run, "GET " + base + " HTTP/1.1\r\n\r\n", "</html>");
  CHECK(page.starts_with("HTTP/1.1 200 OK"));
  CHECK(page.find("content=\"t0\"") != std::string::npos);
  const auto get = [&](const std::string& path, const std::string& want) {
    return hub_request(hub, run, "GET " + path + " HTTP/1.1\r\n\r\n", want);
  };
  check_assets(get, base, watch_page());
  const std::string root_default =
      hub_request(hub, run, "GET / HTTP/1.1\r\n\r\n", "\r\n\r\n");
  CHECK(root_default.starts_with("HTTP/1.1 302 Found"));
  CHECK(root_default.find("Location: http://127.0.0.1:47902/\r\n") !=
        std::string::npos);
  const std::string root_host = hub_request(
      hub, run, "GET / HTTP/1.1\r\nHost: Mac-mini.local:47901\r\n\r\n",
      "\r\n\r\n");
  CHECK(root_host.starts_with("HTTP/1.1 302 Found"));
  CHECK(root_host.find("Location: http://Mac-mini.local:47902/\r\n") !=
        std::string::npos);
  const std::string root_bare_host = hub_request(
      hub, run, "GET / HTTP/1.1\r\nHost: 192.168.1.10\r\n\r\n", "\r\n\r\n");
  CHECK(root_bare_host.starts_with("HTTP/1.1 302 Found"));
  CHECK(root_bare_host.find("Location: http://192.168.1.10:47902/\r\n") !=
        std::string::npos);
  CHECK(hub_request(hub, run,
                    "POST " + base + "stop?token=t0 HTTP/1.1\r\n\r\n", "}")
            .ends_with("{\"stopped\":true}"));
  CHECK(stops == 1);

  Socket viewer = connect_local(hub.port());
  viewer.send_all("GET " + base + "events HTTP/1.1\r\n\r\n");
  CHECK(through_hub(hub, run, viewer, "\r\n\r\n")
            .find("text/event-stream") != std::string::npos);
  run.add_log("{\"line\":\"one\"}");
  CHECK(through_hub(hub, run, viewer, "\"one\"").find("event: log") !=
        std::string::npos);

  const std::string moved = hub_request(
      hub, run, "GET /runs/2026-11-23-mg-07-testing-1?token=t0 HTTP/1.1\r\n\r\n",
      "\r\n\r\n");
  CHECK(moved.find("Location: " + base + "?token=t0\r\n") != std::string::npos);
  for (const std::string live : {"/live", "/live/", "/live/mg-07"}) {
    CHECK(hub_request(hub, run, "GET " + live + " HTTP/1.1\r\n\r\n",
                      "\r\n\r\n")
              .find("Location: " + base + "\r\n") != std::string::npos);
  }
  CHECK(hub_request(hub, run, "GET /live/mg-99 HTTP/1.1\r\n\r\n", "</html>")
            .starts_with("HTTP/1.1 404"));
  CHECK(hub_request(hub, run, "GET /runs/gone/ HTTP/1.1\r\n\r\n", "</html>")
            .find("is not live") != std::string::npos);
}

// A finished run's folder under /runs/NAME/: its page from the hub's build
// with its scripts and styles, its row, its files (never the wire log, never
// outside the folder), and the runs list.
void check_hub_past_run() {
  const std::string runs = kDir + "-runs";
  fs::remove_all(runs);
  const std::string folder = runs + "/2026-11-23-mg-06-testing-1";
  fs::create_directories(folder);
  {
    pa::FileIO log(folder + "/story.log",
                   pa::FileMode::WRITE | pa::FileMode::BINARY);
    log.write(std::string("[Story] mg-06: start, 1 events\n"));
    pa::FileIO wire(folder + "/wire.jsonl",
                    pa::FileMode::WRITE | pa::FileMode::BINARY);
    wire.write(std::string("{\"dir\":\"in\",\"msg\":{},\"t_ms\":5.0}\n"));
  }
  WatchServer idle(WatchOptions{"127.0.0.1", 0, ""},
                   WatchHooks{[] { return WatchFrame{}; }, [] { return false; }});
  WatchHub hub(HubOptions{"127.0.0.1", 0, runs + "/.watch", "", runs});
  const std::string base = "/runs/2026-11-23-mg-06-testing-1/";
  const auto get = [&](const std::string& path, const std::string& want) {
    return hub_request(hub, idle, "GET " + path + " HTTP/1.1\r\n\r\n", want);
  };
  const std::string page = get(base, "</html>");
  CHECK(page.find("GamePilot Run") != std::string::npos);
  CHECK(page.find("data-view-action=\"wide\"") != std::string::npos);
  CHECK(page.find("data-view-action=\"fullscreen\"") != std::string::npos);
  check_assets(get, base, run_page());
  CHECK(get(base + "record.json", "}").find("\"checkpoint\":\"mg-06\"") !=
        std::string::npos);
  CHECK(get(base + "files/story.log", "events\n").ends_with("1 events\n"));
  CHECK(get(base + "files/wire.jsonl", "\n\n").starts_with("HTTP/1.1 404"));
  CHECK(get(base + "files/../../x", "\n\n").starts_with("HTTP/1.1 404"));
  CHECK(get("/runs/../x/", "\n\n").starts_with("HTTP/1.1 404"));
  CHECK(get(base + "probes.json", "}}").find("\"lines\":1") !=
        std::string::npos);
  CHECK(get(base + "events", "\n\n").starts_with("HTTP/1.1 404"));
  CHECK(get("/history.json", "]").find("2026-11-23-mg-06-testing-1") !=
        std::string::npos);
}

// A view-only source in the registry: listed under its name with its
// source, its page passed through, and never /live's newest run.
void check_hub_sources() {
  fs::remove_all(kDir);
  WatchServer source(WatchOptions{"127.0.0.1", 0, ""},
                     WatchHooks{[] { return WatchFrame{}; },
                                [] { return false; }});
  source.set_source("{\"state\":\"stale\",\"detail\":\"x\"}");
  RegistryEntry view = entry(own_pid(), "");
  view.port = source.port();
  view.backend = "view";
  view.run_folder.clear();
  view.name = "pacc-maxlair-A";
  view.source = "pacc-window";
  const RegistryFile file(kDir, view);
  WatchHub hub(HubOptions{"127.0.0.1", 0, kDir, "", ""});
  const auto get = [&](const std::string& path, const std::string& want) {
    return hub_request(hub, source, "GET " + path + " HTTP/1.1\r\n\r\n",
                       want);
  };
  const std::string runs = get("/runs.json", "]");
  CHECK(runs.find("\"run\":\"pacc-maxlair-A\"") != std::string::npos);
  CHECK(runs.find("\"source\":\"pacc-window\"") != std::string::npos);
  CHECK(get("/runs/pacc-maxlair-A/summary.json", "}}")
            .find("\"source\":{\"state\":\"stale\"") != std::string::npos);
  CHECK(get("/live", "</html>").starts_with("HTTP/1.1 404"));
}


// A series' record as the runner writes it (series_watch.mli): three
// checkpoints, the first passed after a retry, the second's run going.
std::string series_json(const std::string& id, std::int64_t pid,
                        const std::string& result, const std::string& run,
                        std::int64_t started_ms = unix_now_ms()) {
  return "{\"series\":\"" + id + "\",\"pid\":" + std::to_string(pid) +
         ",\"game\":\"plza\",\"program\":\"plza.autostory\","
         "\"from\":\"01.00a\",\"to\":\"01.01\",\"mode\":\"testing\","
         "\"backend\":\"switch\",\"started_ms\":" +
         std::to_string(started_ms) + ",\"result\":\"" + result + "\"" +
         (run.empty() ? "" : ",\"run\":\"" + run + "\"") +
         ",\"checkpoints\":["
         "{\"id\":\"01.00a\",\"state\":\"passed\",\"runs\":["
         "{\"run\":\"a1\",\"n\":1,\"attempt\":1,\"result\":\"fail\"},"
         "{\"run\":\"a2\",\"n\":1,\"attempt\":2,\"result\":\"pass\"}]},"
         "{\"id\":\"mg-07\",\"state\":\"current\",\"runs\":["
         "{\"run\":\"2026-11-23-mg-07-testing-1\",\"n\":1,\"attempt\":1,"
         "\"result\":\"running\"}]},"
         "{\"id\":\"01.01\",\"state\":\"pending\",\"runs\":[]}]}";
}

void write_series(const std::string& registry, const std::string& id,
                  const std::string& json) {
  fs::create_directories(registry + "/series");
  pa::FileIO file(registry + "/series/" + id + ".json",
                  pa::FileMode::WRITE | pa::FileMode::BINARY);
  file.write(json + "\n");
}

void check_series_record() {
  const auto read = parse_series_record(series_json(
      "s1", 42, "running", "2026-11-23-mg-07-testing-1", 1795435100000));
  CHECK(read && read->id == "s1" && read->pid == 42 &&
        read->started_ms == 1795435100000 && read->result == "running" &&
        read->run == "2026-11-23-mg-07-testing-1");
  CHECK(read && read->runs == std::vector<std::string>(
                                  {"a1", "a2", "2026-11-23-mg-07-testing-1"}));
  const auto between =
      parse_series_record(series_json("s1", 42, "running", ""));
  CHECK(between && between->run.empty());
  for (const char* bad :
       {"", "not json", "[1]", "{\"pid\":1}", "{\"series\":\"../x\",\"pid\":1}",
        "{\"series\":\"s\",\"pid\":0}"}) {
    CHECK(!parse_series_record(bad));
  }

  // Live: the runner's pid is alive (and not recycled) and the series has not
  // ended.
  fs::remove_all(kDir);
  CHECK(live_series(kDir).empty());  // no folder yet
  constexpr std::int64_t kDead = 999999001;
  const std::int64_t stale_ms = *process_start_ms(own_pid()) - 60000;
  write_series(kDir, "s-live", series_json("s-live", own_pid(), "running", ""));
  write_series(kDir, "s-dead", series_json("s-dead", kDead, "running", ""));
  write_series(kDir, "s-recycled",
               series_json("s-recycled", own_pid(), "running", "", stale_ms));
  write_series(kDir, "s-done", series_json("s-done", own_pid(), "pass", ""));
  pa::FileIO junk(kDir + "/series/junk.json",
                  pa::FileMode::WRITE | pa::FileMode::BINARY);
  junk.write(std::string("{"));
  const auto live = live_series(kDir);
  CHECK(live.size() == 1 && live[0].id == "s-live");
  // Any record, live or not, by its id.
  const auto done = read_series_record(kDir, "s-done");
  CHECK(done && done->result == "pass");
  CHECK(!read_series_record(kDir, "s-none"));
  CHECK(!read_series_record(kDir, "../series/s-done"));
}

// The hub's lists with a series: its runs carry its id; /live goes to the
// series while it is the newest, even between its runs.
void check_hub_series_lists() {
  const SeriesRecord series = *parse_series_record(series_json(
      "s1", 42, "running", "2026-11-23-mg-07-testing-1", 1795435100000));
  RegistryEntry in_series = entry(12, "mg-07");
  in_series.started_ms = 1795435200000;
  RegistryEntry alone = entry(13, "mg-05");
  alone.started_ms = 1795435000000;  // before the series
  const std::string json = hub_runs_json({in_series, alone}, {series});
  CHECK(json.find("\"series\":\"s1\"") != std::string::npos);
  CHECK(json.find("\"series\":\"\"") != std::string::npos);  // mg-05's
  CHECK(hub_runs_json({}, {}) == "[]");

  CHECK(hub_live_path({in_series, alone}, {series}, "") == "/series/s1/");
  CHECK(hub_live_path({alone}, {series}, "") == "/series/s1/");  // between runs
  RegistryEntry newer = alone;
  newer.started_ms = 1795435300000;
  CHECK(hub_live_path({in_series, newer}, {series}, "") ==
        "/runs/2026-11-23-mg-05-testing-1/");
  CHECK(hub_live_path({in_series}, {}, "") ==
        "/runs/2026-11-23-mg-07-testing-1/");
  CHECK(hub_live_path({in_series, alone}, {series}, "mg-05") ==
        "/runs/2026-11-23-mg-05-testing-1/");
  CHECK(hub_live_path({}, {}, "").empty());
  const std::string listed = hub_series_json({series});
  CHECK(listed.starts_with("[{") &&
        listed.find("\"series\":\"s1\"") != std::string::npos &&
        listed.find("\"from\":\"01.00a\"") != std::string::npos);
}

// A series' page under /series/ID/: the page with the token of the run
// going and its scripts and styles (between runs too), its record, its data
// and Stop passed on to that run's daemon, and an answer that says "between
// runs" while none goes.
void check_hub_series_page() {
  fs::remove_all(kDir);
  int stops = 0;
  WatchServer run(WatchOptions{"127.0.0.1", 0, "t0"},
                  WatchHooks{[] { return WatchFrame{"image/png", "P"}; },
                             [&stops] {
                               stops++;
                               return true;
                             }});
  RegistryEntry own = entry(own_pid(), "mg-07");
  own.port = run.port();
  const RegistryFile file(kDir, own);
  write_series(
      kDir, "s1",
      series_json("s1", own_pid(), "running", "2026-11-23-mg-07-testing-1"));
  WatchHub hub(HubOptions{"127.0.0.1", 0, kDir, "", ""});
  const auto get = [&](const std::string& path, const std::string& want) {
    return hub_request(hub, run, "GET " + path + " HTTP/1.1\r\n\r\n", want);
  };

  const std::string page = get("/series/s1/", "</html>");
  CHECK(page.starts_with("HTTP/1.1 200 OK"));
  CHECK(page.find("content=\"t0\"") != std::string::npos);
  check_assets(get, "/series/s1/", watch_page());
  CHECK(get("/series/s1", "\r\n\r\n").find("Location: /series/s1/\r\n") !=
        std::string::npos);
  CHECK(get("/series/s1/series.json", "]}").find("\"checkpoints\":[") !=
        std::string::npos);
  CHECK(get("/series.json", "]").find("\"series\":\"s1\"") !=
        std::string::npos);
  CHECK(get("/runs.json", "]").find("\"series\":\"s1\"") != std::string::npos);
  CHECK(get("/live", "\r\n\r\n").find("Location: /series/s1/\r\n") !=
        std::string::npos);
  CHECK(hub_request(hub, run, "POST /series/s1/stop?token=t0 HTTP/1.1\r\n\r\n",
                    "}")
            .ends_with("{\"stopped\":true}"));
  CHECK(stops == 1);
  Socket viewer = connect_local(hub.port());
  viewer.send_all("GET /series/s1/events HTTP/1.1\r\n\r\n");
  CHECK(through_hub(hub, run, viewer, "\r\n\r\n").find("text/event-stream") !=
        std::string::npos);

  // Between runs: the page still opens (it waits for the next run), its data
  // does not.
  write_series(kDir, "s1", series_json("s1", own_pid(), "running", ""));
  CHECK(get("/series/s1/", "</html>").starts_with("HTTP/1.1 200 OK"));
  check_assets(get, "/series/s1/", watch_page());
  CHECK(get("/series/s1/events", "\n\n").starts_with("HTTP/1.1 503"));
  CHECK(get("/series/s9/", "</html>").starts_with("HTTP/1.1 404"));
  CHECK(get("/series/../x/", "\n\n").starts_with("HTTP/1.1 404"));
}

// RegistryFile::update rewrites the entry atomically in place as attached runs
// come and go on a persistent console session.
void check_entry_file_update() {
  fs::remove_all(kDir);
  std::string path;
  {
    const std::int64_t t0 = unix_now_ms();
    RegistryEntry idle = entry(own_pid(), "manual-console-a", t0);
    idle.backend = "switch";
    idle.run_folder = "/runs/manual-console-a";
    RegistryFile file(kDir, idle);
    path = file.path();
    auto live = live_entries(kDir);
    CHECK(live.size() == 1 && live[0].checkpoint == "manual-console-a" &&
          live[0].run_folder == "/runs/manual-console-a" &&
          live[0].started_ms == t0);

    RegistryEntry attached = idle;
    attached.run_folder = "/runs/2026-12-31-02.31-1";
    attached.checkpoint = "02.31";
    attached.started_ms = t0 + 50;
    file.update(attached);
    CHECK(!fs::exists(path + ".partial"));
    live = live_entries(kDir);
    CHECK(live.size() == 1 && live[0].checkpoint == "02.31" &&
          live[0].run_folder == "/runs/2026-12-31-02.31-1" &&
          live[0].started_ms == t0 + 50);

    file.update(idle);
    live = live_entries(kDir);
    CHECK(live.size() == 1 && live[0].checkpoint == "manual-console-a" &&
          live[0].run_folder == "/runs/manual-console-a" &&
          live[0].started_ms == t0);
  }
  CHECK(!fs::exists(path));
}

// Switch console session redirects (#1000 Phase 7b): while a run or series is
// live on a Switch session, /runs/NAME[/], /series/ID[/], and /live[/CP]
// redirect 302 to http://<host>:<watch_port>/; sub-assets stay served directly;
// once the run/series ends, /runs/NAME/ and /series/ID/ serve the static record
// pages as before, while mGBA keeps pass-through.
void check_hub_switch_redirects() {
  // Pure hub_live_location checks across Switch, mGBA, series, and sources.
  const std::int64_t now = unix_now_ms();
  RegistryEntry sw = entry(21, "02.31", now);
  sw.backend = "switch";
  sw.port = 47910;
  sw.run_folder = "/runs/2026-12-31-02.31-1";
  RegistryEntry mg = entry(22, "mg-05", now - 100);
  const SeriesRecord sw_series = *parse_series_record(
      series_json("s-sw", 42, "running", "2026-12-31-02.31-1", now - 50));
  const SeriesRecord sw_between = *parse_series_record(
      series_json("s-sw", 42, "running", "", now + 50));
  const SeriesRecord mg_series = *parse_series_record(
      series_json("s-mg", 43, "running", "2026-11-23-mg-05-testing-1", now));
  RegistryEntry ext_src = sw;
  ext_src.source = "pacc-window";

  CHECK(hub_live_location({sw, mg}, {}, "", "Mac-mini.local") ==
        "http://Mac-mini.local:47910/");
  CHECK(hub_live_location({sw, mg}, {sw_series}, "", "Mac-mini.local") ==
        "http://Mac-mini.local:47910/");
  CHECK(hub_live_location({sw, mg}, {sw_between}, "", "Mac-mini.local") ==
        "/series/s-sw/");
  CHECK(hub_live_location({sw, mg}, {}, "mg-05", "Mac-mini.local") ==
        "/runs/2026-11-23-mg-05-testing-1/");
  CHECK(hub_live_location({mg}, {mg_series}, "", "Mac-mini.local") ==
        "/series/s-mg/");
  CHECK(hub_live_location({ext_src}, {}, "", "Mac-mini.local").empty());
  CHECK(hub_live_location({}, {}, "", "Mac-mini.local").empty());

  // End-to-end HTTP checks with WatchHub + Switch WatchServer.
  const std::string runs = kDir + "-switch";
  const std::string reg = runs + "/.watch";
  const std::string run_name = "2026-12-31-02.31-1";
  const std::string folder = runs + "/" + run_name;
  fs::remove_all(runs);
  fs::create_directories(folder);
  {
    pa::FileIO log(folder + "/story.log",
                   pa::FileMode::WRITE | pa::FileMode::BINARY);
    log.write(std::string("[Story] 02.31: start\n"));
    pa::FileIO wire(folder + "/wire.jsonl",
                    pa::FileMode::WRITE | pa::FileMode::BINARY);
    wire.write(std::string("{\"dir\":\"in\",\"msg\":{},\"t_ms\":5.0}\n"));
  }
  WatchServer session(WatchOptions{"127.0.0.1", 0, "t-sw"},
                      WatchHooks{[] { return WatchFrame{"image/png", "P"}; },
                                 [] { return true; }});
  const std::string port_str = std::to_string(session.port());
  RegistryEntry idle{own_pid(),
                     session.port(),
                     "0.0.0.0",
                     "switch",
                     runs + "/manual-console-a",
                     "manual-console-a",
                     now - 1000};
  RegistryEntry attached = idle;
  attached.run_folder = folder;
  attached.checkpoint = "02.31";
  attached.started_ms = now;
  RegistryFile file(reg, attached);
  write_series(reg, "s-sw",
               series_json("s-sw", own_pid(), "running", run_name, now - 10));
  WatchHub hub(HubOptions{"127.0.0.1", 0, reg, "", runs});

  const auto req = [&](const std::string& path, const std::string& host_hdr,
                       const std::string& want) {
    std::string head = "GET " + path + " HTTP/1.1\r\n";
    if (!host_hdr.empty()) {
      head += "Host: " + host_hdr + "\r\n";
    }
    head += "\r\n";
    return hub_request(hub, session, head, want);
  };

  // Live /runs/<name>/ and /runs/<name> redirect to the console's watch page.
  const std::string run_default =
      req("/runs/" + run_name + "/", "", "\r\n\r\n");
  CHECK(run_default.starts_with("HTTP/1.1 302 Found"));
  CHECK(run_default.find("Location: http://127.0.0.1:" + port_str + "/\r\n") !=
        std::string::npos);

  const std::string run_lan =
      req("/runs/" + run_name + "/", "Mac-mini.local:47901", "\r\n\r\n");
  CHECK(run_lan.starts_with("HTTP/1.1 302 Found"));
  CHECK(run_lan.find("Location: http://Mac-mini.local:" + port_str + "/\r\n") !=
        std::string::npos);

  const std::string run_bare =
      req("/runs/" + run_name + "?token=t-sw", "192.168.1.10", "\r\n\r\n");
  CHECK(run_bare.starts_with("HTTP/1.1 302 Found"));
  CHECK(run_bare.find("Location: http://192.168.1.10:" + port_str +
                      "/?token=t-sw\r\n") != std::string::npos);

  const std::string run_ipv6 =
      req("/runs/" + run_name + "/", "[::1]:47901", "\r\n\r\n");
  CHECK(run_ipv6.starts_with("HTTP/1.1 302 Found"));
  CHECK(run_ipv6.find("Location: http://[::1]:" + port_str + "/\r\n") !=
        std::string::npos);

  // Sub-assets under /runs/<name>/ are served directly, never redirected.
  CHECK(req("/runs/" + run_name + "/record.json", "", "}")
            .starts_with("HTTP/1.1 200 OK"));
  CHECK(req("/runs/" + run_name + "/probes.json", "", "}")
            .starts_with("HTTP/1.1 200 OK"));
  const std::string story =
      req("/runs/" + run_name + "/files/story.log", "", "02.31");
  CHECK(story.starts_with("HTTP/1.1 200 OK"));
  CHECK(story.find("[Story] 02.31: start") != std::string::npos);
  CHECK(req("/runs/" + run_name + "/summary.json", "", "}")
            .starts_with("HTTP/1.1 200 OK"));
  CHECK(req("/runs/" + run_name + "/watch.css", "", "\r\n\r\n")
            .starts_with("HTTP/1.1 200 OK"));

  // Live /series/<id>/ and /series/<id> redirect to the console's watch page;
  // /series/<id>/series.json and assets stay 200.
  const std::string ser_slash =
      req("/series/s-sw/", "Mac-mini.local:47901", "\r\n\r\n");
  CHECK(ser_slash.starts_with("HTTP/1.1 302 Found"));
  CHECK(ser_slash.find("Location: http://Mac-mini.local:" + port_str +
                       "/\r\n") != std::string::npos);

  const std::string ser_bare =
      req("/series/s-sw?token=t-sw", "Mac-mini.local:47901", "\r\n\r\n");
  CHECK(ser_bare.starts_with("HTTP/1.1 302 Found"));
  CHECK(ser_bare.find("Location: http://Mac-mini.local:" + port_str +
                      "/?token=t-sw\r\n") != std::string::npos);

  CHECK(req("/series/s-sw/series.json", "", "]}")
            .starts_with("HTTP/1.1 200 OK"));
  CHECK(req("/series/s-sw/watch.css", "", "\r\n\r\n")
            .starts_with("HTTP/1.1 200 OK"));

  // /live, /live/, and /live/<cp> redirect directly to the console watch page.
  for (const std::string path : {"/live", "/live/", "/live/02.31"}) {
    const std::string live_resp =
        req(path, "Mac-mini.local:47901", "\r\n\r\n");
    CHECK(live_resp.starts_with("HTTP/1.1 302 Found"));
    CHECK(live_resp.find("Location: http://Mac-mini.local:" + port_str +
                         "/\r\n") != std::string::npos);
  }
  const std::string live_q = req("/live?token=t-sw", "", "\r\n\r\n");
  CHECK(live_q.starts_with("HTTP/1.1 302 Found"));
  CHECK(live_q.find("Location: http://127.0.0.1:" + port_str +
                    "/?token=t-sw\r\n") != std::string::npos);

  // Once the run and series end, /runs/<name>/ and /series/<id>/ serve the
  // static record pages as before, while /live follows the idle console page.
  file.update(idle);
  write_series(reg, "s-sw",
               series_json("s-sw", own_pid(), "pass", "", now - 10));

  const std::string ended_run = req("/runs/" + run_name + "/", "", "</html>");
  CHECK(ended_run.starts_with("HTTP/1.1 200 OK"));
  CHECK(ended_run.find("GamePilot Run") != std::string::npos);
  const std::string ended_run_bare = req("/runs/" + run_name, "", "\r\n\r\n");
  CHECK(ended_run_bare.starts_with("HTTP/1.1 302 Found"));
  CHECK(ended_run_bare.find("Location: /runs/" + run_name + "/\r\n") !=
        std::string::npos);

  const std::string ended_ser = req("/series/s-sw/", "", "</html>");
  CHECK(ended_ser.starts_with("HTTP/1.1 200 OK"));
  const std::string ended_ser_bare = req("/series/s-sw", "", "\r\n\r\n");
  CHECK(ended_ser_bare.starts_with("HTTP/1.1 302 Found"));
  CHECK(ended_ser_bare.find("Location: /series/s-sw/\r\n") !=
        std::string::npos);

  const std::string idle_live = req("/live", "", "\r\n\r\n");
  CHECK(idle_live.starts_with("HTTP/1.1 302 Found"));
  CHECK(idle_live.find("Location: http://127.0.0.1:" + port_str + "/\r\n") !=
        std::string::npos);

  fs::remove_all(runs);
}

}  // namespace

int main() {
  init_sockets();
  check_entry_json();
  check_entry_file();
  check_entry_file_update();
  check_stale_entries();
  check_hub();
  check_hub_pass_through();
  check_hub_past_run();
  check_hub_sources();
  check_series_record();
  check_hub_series_lists();
  check_hub_series_page();
  check_hub_switch_redirects();
  fs::remove_all(kDir);
  return TEST_RESULT();
}
