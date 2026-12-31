// Runs attached to a daemon that serves many (a console's session, v1.29,
// protocol/v1 "Run records"): a hello with `run` sends that connection's wire
// log lines, the watch notes and the recorded frames to the run's folder until
// the connection closes, then the daemon's own recording goes on.

#include <cstdio>

#include "Common/Cpp/Filesystem/Filesystem.h"
#include "server.h"
#include "watch_server.h"

namespace gamepilot {

namespace {

RecordMode record_mode_of(const std::string& record) {
  if (record == "frames") {
    return RecordMode::kAlways;
  }
  if (record == "on_input") {
    return RecordMode::kOnInput;
  }
  return RecordMode::kOff;
}

}  // namespace

RecordMode Server::record_mode() const {
  return run_ ? run_->record : options_.record;
}

InputRecord* Server::inputs() {
  if (run_) {
    return run_->inputs ? &*run_->inputs : nullptr;
  }
  return input_record_ ? &*input_record_ : nullptr;
}

RunJournal* Server::notes() {
  if (run_) {
    return run_->journal ? &*run_->journal : nullptr;
  }
  return journal_ ? &*journal_ : nullptr;
}

void Server::record_frames(const std::string& folder, RecordMode mode) {
  if (folder.empty() || mode == RecordMode::kOff) {
    if (FrameStream* frames = stream()) {
      frames->stop_recording();
    }
    return;
  }
  if (stream() == nullptr) {
    record_stream_ = std::make_unique<FrameStream>(options_.stream);
  }
  // How often and how wide: Watch-Page.md, Recording.
  stream()->record_to(
      RecordOptions{folder + "/frames", options_.record_every_ms,
                    options_.record_width, clock_zero_unix_ms_,
                    options_.record_max_bytes, mode == RecordMode::kAlways});
  std::fprintf(stderr, "daemon: recording frames to %s/frames%s\n",
               folder.c_str(),
               mode == RecordMode::kOnInput ? " (on input)" : "");
}

// Inside handle_line, before the hello is logged, so the hello is the run
// log's first line; a refusal is logged where the daemon's own lines go.
void Server::attach_run(ClientConnection& client, const Request& request) {
  if (request.method != "hello") {
    return;
  }
  const HelloParams hello = decode_hello(request.params);
  if (!hello.run) {
    return;
  }
  if (run_ && run_->conn != client.number) {
    throw run_attached_refusal(run_->conn);
  }
  if (run_) {
    end_run();
  }
  start_run(client.number, *hello.run);
}

void Server::start_run(int conn, const HelloRun& run) {
  pa::Filesystem::create_directories(run.folder);
  auto scope = std::make_unique<RunScope>();
  scope->conn = conn;
  scope->folder = run.folder;
  scope->record = record_mode_of(run.record);
  const std::string log = run.folder + "/wire.jsonl";
  if (!scope->log.open(log, pa::FileMode::APPEND | pa::FileMode::BINARY)) {
    std::fprintf(stderr, "daemon: cannot open the run's wire log %s\n",
                 log.c_str());
  }
  scope->journal.emplace(
      run.folder,
      DaemonRecord{backend_.info().kind, clock_zero_unix_ms_,
                   scope->record != RecordMode::kOff,
                   keep_awake_.options().idle_ms / 1000},
      run.checkpoint);
  if (scope->record == RecordMode::kOnInput) {
    scope->inputs.emplace(run.folder, clock_zero_unix_ms_);
  }
  run_ = std::move(scope);
  update_registry(run.folder, run.checkpoint, unix_now_ms());
  std::fprintf(stderr, "daemon: run %s attached on client %d: %s\n",
               run.checkpoint.c_str(), conn, run.folder.c_str());
  record_frames(run.folder, run_->record);
}

void Server::end_run() {
  if (InputRecord* record = inputs()) {
    record->release(clock_.now_ms());
  }
  std::fprintf(stderr, "daemon: run on client %d ended: %s\n", run_->conn,
               run_->folder.c_str());
  run_.reset();
  update_registry(options_.run_folder, options_.checkpoint, watch_started_ms_);
  record_frames(options_.record != RecordMode::kOff ? options_.run_folder : "",
                options_.record);
}

pa::JsonObject Server::set_viewport(const pa::JsonObject& params) {
  const ViewportSetParams set = decode_viewport_set(params);
  const std::optional<Viewport> viewport =
      parse_viewport(set.viewport, backend_.info().viewport);
  if (!viewport) {
    throw RpcError(kInvalidParams, "not a viewport: " + set.viewport);
  }
  try {
    backend_.set_viewport(*viewport);
  } catch (const BackendError& error) {
    throw RpcError(kInvalidParams, error.what());
  }
  if (watch_) {
    watch_->set_info(to_line(pa::JsonValue(hello_result(backend_.info()))));
  }
  std::fprintf(stderr, "daemon: viewport set to %s\n", set.viewport.c_str());
  return viewport_set_result(backend_.info().viewport);
}

}  // namespace gamepilot
