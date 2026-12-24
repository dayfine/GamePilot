#include "server.h"

#include "switch_geometry.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <opencv2/imgcodecs.hpp>
#include <vector>

namespace gamepilot {

namespace {

RpcError backend_error(const std::exception& error) {
  pa::JsonObject data;
  data["detail"] = std::string(error.what());
  return RpcError(kBackendError, "backend error", std::move(data));
}

// A frame this far behind its slot is not caught up; pacing restarts from now.
constexpr double kMaxLagMs = 250;
// Longest wait between two network polls while pacing.
constexpr double kMaxPollMs = 50;
// Longest wait for a captured frame before the live loop polls the network
// and the input schedule again.
constexpr double kLivePollMs = 5;

bool has_every_probe(const ClientConnection& client) {
  return std::any_of(client.probes.begin(), client.probes.end(),
                     [](const FrameProbe& probe) {
                       return probe.spec.delivery == "every";
                     });
}

}  // namespace

Server::Server(Backend& backend, ServerOptions options, const Clock& clock)
    : backend_(backend),
      options_(std::move(options)),
      clock_(clock),
      listener_(listen_local(options_.port)),
      schedule_(backend.info().frame_rate),
      keep_awake_(options_.keepawake, clock_.now_ms()) {
  if (!(options_.speed > 0)) {
    throw std::runtime_error("speed must be above 0");
  }
  game_zero_ms_ = clock_.now_ms();
  if (keep_awake_.on() && !keep_awake_key(keep_awake_.key())) {
    throw std::runtime_error("bad keep-awake key " + keep_awake_.key());
  }
  if (!options_.log_path.empty()) {
    if (!wire_log_.open(options_.log_path,
                        pa::FileMode::WRITE | pa::FileMode::BINARY)) {
      throw std::runtime_error("cannot open wire log " + options_.log_path);
    }
  }
  rebase_pacing();
  clock_zero_unix_ms_ = static_cast<double>(unix_now_ms()) - clock_.now_ms();
  const bool record =
      options_.record != RecordMode::kOff && !options_.run_folder.empty();
  if (!options_.run_folder.empty()) {
    journal_.emplace(options_.run_folder,
                     DaemonRecord{backend_.info().kind, clock_zero_unix_ms_,
                                  record, options_.keepawake.idle_ms / 1000},
                     options_.checkpoint);
    if (options_.record == RecordMode::kOnInput) {
      input_record_.emplace(options_.run_folder, clock_zero_unix_ms_);
    }
  }
  if (options_.watch) {
    start_watch();
  }
  if (record) {
    record_frames(options_.run_folder, options_.record);
  }
  if (keep_awake_.on()) {
    std::fprintf(stderr,
                 "daemon: keep-awake: %s after %.0f s with no input, never "
                 "during a client's batch\n",
                 keep_awake_.key().c_str(), options_.keepawake.idle_ms / 1000);
  }
}

FrameStream* Server::stream() {
  if (watch_) {
    return &watch_->stream();
  }
  return record_stream_.get();
}

void Server::update_recording_active() {
  if (record_mode() != RecordMode::kOnInput) {
    return;
  }
  FrameStream* frames = stream();
  if (frames == nullptr) {
    return;
  }
  const double now = clock_.now_ms();
  const bool leased =
      lease_.holder().has_value() &&
      (now - last_client_input_ms_ <= options_.record_lease_idle_ms);
  const bool active =
      leased || !batch_owners_.empty() ||
      (now - last_client_input_ms_ <= options_.record_input_tail_ms);
  frames->set_recording_active(active);
}

bool Server::batch_pending() const {
  return backend_.info().timing == Timing::kLive
             ? live_schedule_.next_event_ms().has_value()
             : !schedule_.empty();
}

// After a long idle, the keep-awake press as a batch of the daemon's own; a
// client's batch, queued or running, or a held lease holds it off
// (keep_awake.h). Each press
// is in the wire log as a `daemon` line.
void Server::keep_awake() {
  if (!keep_awake_.on() || !backend_.info().takes_input) {
    return;
  }
  const double now = clock_.now_ms();
  const bool pending = batch_pending();
  if (pending) {
    keep_awake_.input(now);
    return;
  }
  const double idle = keep_awake_.idle_ms(now);
  if (!keep_awake_.due(now, pending, lease_.holder().has_value())) {
    return;
  }
  const std::string batch(kKeepAwakeBatch);
  if (backend_.info().timing == Timing::kLive) {
    live_schedule_.submit(batch, keep_awake_.press(), now, std::nullopt,
                          /*keep_awake=*/true);
  } else {
    schedule_.submit(batch, keep_awake_.press(), backend_.seq());
  }
  keep_awake_.pressed(now);
  log("daemon", keepawake_notification(keep_awake_.key(), idle));
  std::fprintf(stderr, "daemon: keep-awake: pressed %s after %.0f s idle\n",
               keep_awake_.key().c_str(), idle / 1000);
}

// A finished batch's notice, to the client that submitted it: the
// keep-awake's own is not sent.
void Server::send_batch_done(const std::string& batch_id, std::int64_t seq,
                             double t_ms) {
  const auto owner =
      std::find_if(batch_owners_.begin(), batch_owners_.end(),
                   [&](const auto& entry) { return entry.first == batch_id; });
  if (owner == batch_owners_.end()) {
    return;
  }
  const int number = owner->second;
  batch_owners_.erase(owner);
  for (auto& client : clients_) {
    if (client->number == number && client->socket.valid()) {
      send(*client, batch_done_notification(batch_id, seq, t_ms));
    }
  }
}

void Server::rebase_pacing() {
  pace_base_ms_ = clock_.now_ms();
  pace_base_seq_ = backend_.seq();
}

void Server::run(const std::atomic<bool>& stop) {
  if (backend_.info().timing == Timing::kLive) {
    run_live(stop);
    // Now, not when the backend goes: a camera place under way is waited for
    // in between.
    clear_input();
  } else {
    run_lockstep(stop);
  }
  if (InputRecord* record = inputs()) {
    const double now =
        backend_.info().timing == Timing::kLive ? clock_.now_ms() : game_ms();
    record->release(now);
  }
}

void Server::run_live(const std::atomic<bool>& stop) {
  while (!stop.load() && !shutdown_) {
    serve_network(0);
    double now = clock_.now_ms();
    for (const KeySegment& segment : live_schedule_.take_due(now)) {
      const double dispatch_ms = clock_.now_ms();
      backend_.queue_keys(segment.keys, segment.sticks, segment.ms);
      InputRecord* record = inputs();
      if (!segment.keep_awake && record != nullptr) {
        if (segment.ms > 0) {
          record->record(dispatch_ms, segment.keys, segment.sticks);
        } else if (!live_schedule_.next_event_ms().has_value()) {
          // A 0 ms cooldown segment (e.g. Drive by Hand stick taps) may pop
          // one pass after take_finished() already popped its batch; write
          // the return to neutral once no further event is queued.
          record->release(dispatch_ms);
        }
      }
      if (segment.batch_start && wire_log_.is_open()) {
        log_batch_dispatch(segment, dispatch_ms);
      }
    }
    const double next =
        live_schedule_.next_event_ms().value_or(now + kMaxPollMs);
    const double wait = std::clamp(next - now, 0.0, kLivePollMs);
    if (const auto frame = backend_.next_frame(wait)) {
      beat_.seq = frame->seq;
      send_probe_results(frame->seq, frame->t_ms);
    }
    now = clock_.now_ms();
    beat_.t_ms = now;
    const auto finished = live_schedule_.take_finished(now);
    for (const EndedBatch& done : finished) {
      send_batch_done(done.batch_id, backend_.seq(), now);
    }
    if (!finished.empty() && !live_schedule_.next_event_ms().has_value() &&
        inputs() != nullptr) {
      inputs()->release(now);
    }
    keep_awake();
  }
}

// Host-to-controller handoff on the daemon clock. The controller call's
// return time does not report when the game consumed the input.
void Server::log_batch_dispatch(const KeySegment& segment, double dispatch_ms) {
  const double queued_ms = clock_.now_ms();
  std::fprintf(stderr,
               "daemon: batch dispatch %s scheduled=%.3fms dispatch=%.3fms "
               "queue_return=%.3fms\n",
               segment.batch_start->c_str(), segment.start_ms, dispatch_ms,
               queued_ms);
}

// Game time on a lockstep backend: the daemon clock when the server started
// plus the frames stepped since at the backend's frame rate, so it runs
// `speed` times as fast as the daemon clock and stops while the emulator
// does.
double Server::game_ms() const {
  return game_zero_ms_ + static_cast<double>(frames_stepped_) * 1000.0 /
                             backend_.info().frame_rate;
}

void Server::run_lockstep(const std::atomic<bool>& stop) {
  const double frame_ms =
      1000.0 / (backend_.info().frame_rate * options_.speed);
  double report_ms = clock_.now_ms();
  std::int64_t report_frames = 0;
  while (!stop.load() && !shutdown_) {
    if (!options_.fast) {
      const double due =
          pace_base_ms_ +
          static_cast<double>(backend_.seq() + 1 - pace_base_seq_) * frame_ms;
      const double now = clock_.now_ms();
      if (now < due) {
        serve_network(
            static_cast<int>(std::ceil(std::min(due - now, kMaxPollMs))));
        continue;
      }
      if (now - due > kMaxLagMs) {
        std::fprintf(
            stderr, "daemon: %.0f ms behind the frame clock; pacing from now\n",
            now - due);
        rebase_pacing();
      }
    }
    serve_network(0);
    keep_awake();
    if (held_for_input_) {
      serve_network(static_cast<int>(kMaxPollMs));
      rebase_pacing();
      continue;
    }
    step_frame();

    const double now = clock_.now_ms();
    if (now - report_ms >= 10000) {
      std::fprintf(stderr, "daemon: seq %lld, %.2f frames/s",
                   static_cast<long long>(backend_.seq()),
                   static_cast<double>(frames_stepped_ - report_frames) *
                       1000.0 / (now - report_ms));
      if (watch_) {
        const std::int64_t frames = watch_cost_.frames_encoded;
        std::fprintf(
            stderr,
            "; watch: %s, %d on the stream, %lld frames polled (%lld bytes "
            "each), %.1f ms in all",
            watch_->has_viewers() ? "viewed" : "no viewer",
            watch_->stream().viewers(),
            static_cast<long long>(frames),
            static_cast<long long>(
                frames > 0 ? watch_cost_.frame_bytes / frames : 0),
            watch_cost_.ms);
      }
      std::fputs("\n", stderr);
      report_ms = now;
      report_frames = frames_stepped_;
    }
  }
}

void Server::step_frame() {
  const KeyMask mask = schedule_.mask_at(backend_.seq());
  if (sent_mask_ != mask) {
    backend_.set_keys(mask);
    sent_mask_ = mask;
    InputRecord* record = inputs();
    if (record != nullptr && (!batch_owners_.empty() || record->held())) {
      record->record(game_ms(), mask, Sticks{});
    }
  }
  const std::int64_t seq = backend_.step();
  frames_stepped_++;
  beat_ = ThreadBeat{"server", seq, clock_.now_ms()};
  send_probe_results(seq, game_ms());
  for (const FinishedBatch& done : schedule_.take_finished(seq)) {
    send_batch_done(done.batch_id, done.seq, game_ms());
  }
}

void Server::send_probe_results(std::int64_t seq, double t_ms) {
  const ClientConnection* watched = watched_client();
  if (watched == nullptr) {
    return;
  }
  const cv::Mat frame = backend_.frame();
  const Viewport& viewport = backend_.info().viewport;
  for (auto& client : clients_) {
    if (client->probes.empty() || !client->socket.valid()) {
      continue;
    }
    std::vector<std::pair<std::string, ProbeResult>> results;
    for (FrameProbe& probe : client->probes) {
      if (!ensure_probe_mapped(probe, client->templates, viewport, frame,
                               client->point_maps)) {
        continue;
      }
      if (std::optional<ProbeResult> result =
              probe.camera_place
                  ? exchange_camera_place(probe, frame, seq, t_ms,
                                          camera_place_worker_)
                  : evaluate_probe(probe, frame, t_ms)) {
        results.emplace_back(probe.spec.id, std::move(*result));
      }
    }
    if (has_every_probe(*client)) {
      if (client->last_every_frame && seq > client->last_every_frame->seq + 1) {
        send(*client, gap_notification(client->last_every_frame->seq + 1,
                                       seq - 1, client->last_every_frame->t_ms,
                                       t_ms));
      }
      client->last_every_frame = FrameStamp{seq, t_ms};
    } else {
      client->last_every_frame.reset();
    }
    pa::JsonObject changed = client->sent_results.take_changed(results);
    send(*client, frame_notification(seq, loads_, t_ms, std::move(changed)));
    if (client.get() != watched) {
      continue;
    }
    if (watch_ && (watch_->has_viewers() || watch_->stream().viewers() > 0)) {
      probed_frame_ = frame;
      probed_seq_ = seq;
      show_probes(seq, client->probes, results);
    } else if (stream() != nullptr && stream()->recording_active()) {
      probed_frame_ = frame;
      probed_seq_ = seq;
    }
  }
}

const ClientConnection* Server::watched_client() const {
  for (const auto& client : clients_) {
    if (!client->probes.empty() && client->socket.valid()) {
      return client.get();
    }
  }
  return nullptr;
}

void Server::serve_network(int timeout_ms) {
  std::vector<const Socket*> sockets{&listener_};
  std::vector<int> numbers;
  for (const auto& client : clients_) {
    sockets.push_back(&client->socket);
    numbers.push_back(client->number);
  }
  const std::size_t page_from = sockets.size();
  if (watch_) {
    const auto page = watch_->sockets();
    sockets.insert(sockets.end(), page.begin(), page.end());
  }
  const auto readable = poll_readable(sockets, timeout_ms);
  // Handling one client's line may drop another (a failed send), so clients
  // are found again by number and removed only after all are served.
  for (std::size_t i = 0; i < numbers.size(); i++) {
    if (!readable[i + 1]) {
      continue;
    }
    for (auto& client : clients_) {
      if (client->number == numbers[i] && client->socket.valid()) {
        read_client(*client);
      }
    }
  }
  std::erase_if(clients_, [](const std::unique_ptr<ClientConnection>& client) {
    return !client->socket.valid();
  });
  if (readable[0]) {
    accept_pending();
  }
  lease_.expire(clock_.now_ms(), batch_pending());
  update_recording_active();
  if (watch_) {
    const double start = clock_.now_ms();
    const auto page_begin =
        readable.begin() + static_cast<std::ptrdiff_t>(page_from);
    watch_->serve(std::vector<bool>(page_begin, readable.end()));
    watch_cost_.ms += clock_.now_ms() - start;
    watch_tick();
  } else if (record_stream_) {
    offer_stream_frame();
  }
}

void Server::accept_pending() {
  Socket socket = accept_client(listener_);
  if (!socket.valid()) {
    return;
  }
  if (clients_.size() >= kMaxClients) {
    const RpcError busy(kInvalidRequest, "busy: the daemon serves " +
                                             std::to_string(kMaxClients) +
                                             " clients at a time");
    socket.send_all(to_line(error_message(pa::JsonValue(), busy)) + "\n");
    return;
  }
  auto client = std::make_unique<ClientConnection>();
  client->number = ++connections_;
  client->socket = std::move(socket);
  std::fprintf(stderr, "daemon: client %d connected\n", client->number);
  clients_.push_back(std::move(client));
}

// A board that does not answer a cancel or a release in time (a noisy serial
// line drops its ack) is logged and served on: the daemon ending would drop
// the person driving and every client with it, and the next input tries the
// board again.
void Server::try_backend(const char* what, const std::function<void()>& call) {
  try {
    call();
  } catch (const BackendError& error) {
    std::fprintf(stderr, "daemon: %s failed, serving on: %s\n", what,
                 error.what());
  }
}

// Drops queued commands and releases every button. On a live backend, also
// clears commands already buffered on the device so a cancelled batch cannot
// delay subsequent inputs.
void Server::clear_input() {
  held_for_input_ = false;
  schedule_.clear();
  live_schedule_.clear();
  batch_owners_.clear();
  if (!backend_.info().takes_input) {
    return;
  }
  if (backend_.info().timing == Timing::kLive) {
    try_backend("dropping the board's queue",
                [this] { backend_.drop_queued_keys(); });
  }
  try_backend("releasing every button", [this] { backend_.set_keys(0); });
  sent_mask_ = KeyMask{0};
  if (InputRecord* record = inputs()) {
    const double now =
        backend_.info().timing == Timing::kLive ? clock_.now_ms() : game_ms();
    record->release(now);
  }
}

// Drops queued commands with no release: a live device's running input goes
// on until the next one replaces it; a stepped backend's keys stay as they
// are until the next batch sets them.
void Server::replace_input() {
  schedule_.clear();
  live_schedule_.clear();
  batch_owners_.clear();
  if (backend_.info().takes_input && backend_.info().timing == Timing::kLive) {
    try_backend("replacing the board's queue",
                [this] { backend_.replace_queued_keys(); });
  }
}

// The connection's probes, templates and point maps go with it; its queued
// batches too when it held the lease (only the holder submits).
void Server::drop_client(ClientConnection& client, const char* reason) {
  if (run_ && run_->conn == client.number) {
    end_run();
  }
  const bool held = lease_.release(client.number);
  std::fprintf(stderr, "daemon: client %d disconnected (%s)%s\n", client.number,
               reason, held ? "; lease released, batches dropped" : "");
  if (held) {
    clear_input();
  }
  client.socket.close();
}

// Reads all the client has sent, not one 4 KiB piece: the loop serves the
// network once a frame when it lags, so a piece per call took 4-14 s to read
// a key-frame gate's two 550 KB template uploads (run 99.55, the walk's
// sticks held back until the uploads were in). Bounded per call, so a client
// that never stops sending cannot hold the frames up.
void Server::read_client(ClientConnection& client) {
  constexpr std::size_t kMaxBytesPerRead = 16u << 20;
  std::size_t read = 0;
  do {
    auto data = client.socket.receive_some();
    if (!data) {
      drop_client(client, "closed");
      return;
    }
    read += data->size();
    if (!client.lines.append(*data)) {
      drop_client(client, "line too long");
      return;
    }
  } while (read < kMaxBytesPerRead && poll_readable({&client.socket}, 0)[0]);
  while (client.socket.valid()) {
    auto line = client.lines.next_line();
    if (!line) {
      break;
    }
    if (!line->empty()) {
      handle_line(client, *line);
    }
  }
}

DaemonStatus Server::status() const {
  DaemonStatus status;
  status.t_ms = clock_.now_ms();
  status.backend = backend_.info().kind;
  status.lease = lease_.holder();
  status.clients = static_cast<std::int64_t>(clients_.size());
  if (status.lease && !status.lease->client.empty()) {
    status.client = status.lease->client;
  }
  bool full = false;
  for (const auto& client : clients_) {
    if (!status.client && client->name) {
      status.client = client->name;
    }
    full = full || std::any_of(client->probes.begin(), client->probes.end(),
                               [](const FrameProbe& probe) {
                                 return probe.spec.delivery == "every";
                               });
  }
  status.fidelity = full ? "full" : "latest";
  status.health = backend_.health();
  status.health.threads.push_back(beat_);
  return status;
}

void Server::refuse_switch_input(const SubmitParams& submit) const {
  if (backend_.info().kind == "switch") {
    return;
  }
  for (const InputCommand& command : submit.commands) {
    if ((command.buttons & kSwitchOnlyKeys) != 0) {
      throw switch_button_refusal(backend_.info().kind, command.buttons);
    }
    if (command.left_stick.has_value()) {
      throw switch_stick_refusal(backend_.info().kind, "left_stick");
    }
    if (command.right_stick.has_value()) {
      throw switch_stick_refusal(backend_.info().kind, "right_stick");
    }
  }
}

// Input methods need the lease: the client takes it or is refused. Returns
// the owner the wire log names on the line, none for other methods. A
// view-only backend refuses input and the lease to everyone.
std::optional<std::string> Server::take_lease(ClientConnection& client,
                                              const std::string& method) {
  const bool input = method == "submit" || method == "cancel" ||
                     method == "backend.load_state" ||
                     method == "backend.reset";
  if (!backend_.info().takes_input &&
      (input || method == "lease.acquire" || method == "keepawake.set")) {
    throw view_only_refusal(backend_.info().kind, method);
  }
  if (!input) {
    return std::nullopt;
  }
  const double now = clock_.now_ms();
  if (const auto holder =
          lease_.input(client.number, client.name.value_or(""), now)) {
    throw lease_refusal(*holder, now);
  }
  return lease_.holder()->owner;
}

void Server::handle_line(ClientConnection& client, const std::string& line) {
  pa::JsonValue id;
  try {
    pa::JsonValue message;
    try {
      message = parse_message(line);
    } catch (const RpcError&) {
      log("in", pa::JsonValue(line), client.number);
      throw;
    }
    if (take_watch_note(message)) {
      return;  // the page's, not the program's: kept off the wire log
    }
    std::optional<Request> request;
    std::optional<std::string> owner;
    try {
      request.emplace(decode_request(message));
      id = request->id.clone();
      owner = take_lease(client, request->method);
      attach_run(client, *request);
    } catch (const RpcError&) {
      log("in", message, client.number);
      throw;
    }
    log("in", message, client.number, owner);
    pa::JsonObject result = dispatch(client, *request);
    if (request->has_id) {
      send(client, result_message(id, std::move(result)));
    }
  } catch (const RpcError& error) {
    send(client, error_message(id, error));
  }
}

pa::JsonObject Server::dispatch(ClientConnection& client,
                                const Request& request) {
  const std::string& method = request.method;
  if (method == "hello") {
    const HelloParams hello = decode_hello(request.params);
    if (hello.protocol != kProtocolVersion) {
      pa::JsonObject data;
      data["supported"] = kProtocolVersion;
      throw RpcError(kProtocolMismatch, "protocol version mismatch",
                     std::move(data));
    }
    client.name = hello.client;
    return hello_result(backend_.info());
  }
  if (method == "status") {
    return status_result(status());
  }
  if (method == "lease.acquire") {
    const LeaseAcquireParams params = decode_lease_acquire(request.params);
    const double now = clock_.now_ms();
    if (params.take_over) {
      // The tool's input still queued or held is dropped and every button
      // released: the person's first press starts from a still controller.
      if (const auto taken =
              lease_.take_over(client.number, params.owner,
                               client.name.value_or(""), params.ttl_ms, now)) {
        std::fprintf(stderr, "daemon: client %d (%s) took the lease from %s\n",
                     client.number, params.owner.c_str(),
                     taken->owner.c_str());
        clear_input();
      }
      last_client_input_ms_ = now;
      return lease_acquire_result(*lease_.holder(), now);
    }
    if (const auto holder =
            lease_.acquire(client.number, params.owner,
                           client.name.value_or(""), params.ttl_ms, now)) {
      throw lease_refusal(*holder, now);
    }
    last_client_input_ms_ = now;
    return lease_acquire_result(*lease_.holder(), now);
  }
  if (method == "lease.release") {
    return lease_release_result(lease_.release(client.number));
  }
  // Its holder's way to end the daemon on every platform (a signal is a hard
  // kill on Windows): every button released, then the loop ends.
  if (method == "shutdown") {
    std::fprintf(stderr, "daemon: shutdown asked by client %d\n",
                 client.number);
    clear_input();
    shutdown_ = true;
    return shutdown_result();
  }
  // The console's holder says which keep-awake is in force (the toggle, a
  // run's default); the daemon never knows why. It needs no lease: a person
  // turns it off while a program holds the input.
  if (method == "keepawake.set") {
    const KeepAwakeSetParams set = decode_keepawake_set(request.params);
    keep_awake_.set(
        KeepAwakeOptions{static_cast<double>(set.seconds) * 1000, set.key},
        clock_.now_ms());
    const std::string setting =
        keep_awake_.on()
            ? set.key + " after " + std::to_string(set.seconds) + " s idle"
            : "off";
    std::fprintf(stderr, "daemon: keep-awake set by client %d: %s\n",
                 client.number, setting.c_str());
    return keepawake_set_result(set.seconds, set.key);
  }
  // The run slot's holder says where the game picture sits (v1.29): for the
  // hellos and subscribes that follow. It needs no lease, as keepawake.set.
  if (method == "viewport.set") {
    return set_viewport(request.params);
  }
  if (method == "backend.save_state") {
    const SaveParams save = decode_save(request.params);
    try {
      return save_result(backend_.save_state(save.path));
    } catch (const BackendError& error) {
      throw backend_error(error);
    }
  }
  if (method == "backend.save_frame") {
    const SaveParams save = decode_save(request.params);
    try {
      save_png(save.path, backend_.frame());
      // The frame a failure saves (failure.png) is recorded too, and one the
      // run keeps for good (kept-*.png); a shot by a client that does not
      // drive (`gamepilot ctl shot`) is neither.
      if (!lease_.holder() || lease_.held_by(client.number)) {
        if (saved_frame_mark(save.path) == kRecordKept) {
          if (FrameStream* frames = stream()) {
            frames->mark(kRecordKept);
          }
        } else {
          mark_failure();
        }
      }
      return save_result(backend_.seq());
    } catch (const BackendError& error) {
      throw backend_error(error);
    }
  }
  if (method == "probe.upload_template" ||
      method == "probe.upload_point_map" || method == "subscribe" ||
      method == "unsubscribe") {
    return dispatch_probes(client, request);
  }
  if (method == "submit" || method == "cancel" ||
      method == "backend.load_state" || method == "backend.reset") {
    return dispatch_input(client, request);
  }
  throw RpcError(kMethodNotFound, "unknown method: " + method);
}

pa::JsonObject Server::dispatch_probes(ClientConnection& client,
                                       const Request& request) {
  if (request.method == "probe.upload_template") {
    const UploadTemplateParams upload = decode_upload_template(request.params);
    const std::optional<std::string> hash =
        client.templates.add_png(upload.png);
    if (!hash) {
      throw RpcError(kInvalidParams, "png does not decode");
    }
    return upload_template_result(*hash);
  }
  if (request.method == "probe.upload_point_map") {
    const UploadPointMapParams upload = decode_upload_point_map(request.params);
    const std::optional<std::string> hash =
        client.point_maps.add(upload.points, upload.descriptors);
    if (!hash) {
      throw RpcError(kInvalidParams,
                     "a point map needs n x 3 finite float32 points and n x "
                     "128 descriptor bytes");
    }
    return upload_point_map_result(*hash);
  }
  if (request.method == "subscribe") {
    const SubscribeParams subscribe = decode_subscribe(request.params);
    const BackendInfo& info = backend_.info();
    std::vector<FrameProbe> mapped;
    for (const ProbeSpec& probe : subscribe.probes) {
      mapped.push_back(map_probe(probe, client.templates, info.viewport,
                                 info.width, info.height, client.point_maps));
    }
    std::vector<std::string> ids;
    for (FrameProbe& probe : mapped) {
      ids.push_back(probe.spec.id);
      std::erase_if(client.probes, [&](const FrameProbe& old) {
        return old.spec.id == probe.spec.id;
      });
      client.probes.push_back(std::move(probe));
    }
    client.sent_results.forget_all();
    return subscribe_result(ids);
  }
  const UnsubscribeParams unsubscribe = decode_unsubscribe(request.params);
  std::vector<std::string> removed;
  for (const std::string& id : unsubscribe.ids) {
    if (std::erase_if(client.probes, [&](const FrameProbe& probe) {
          return probe.spec.id == id;
        }) > 0) {
      client.sent_results.forget(id);
      removed.push_back(id);
    }
  }
  if (!has_every_probe(client)) {
    client.last_every_frame.reset();
  }
  return unsubscribe_result(removed);
}

// Submit, cancel, load_state and reset: take_lease already let the client in.
pa::JsonObject Server::dispatch_input(ClientConnection& client,
                                      const Request& request) {
  const std::string& method = request.method;
  if (method == "backend.load_state" || method == "backend.reset") {
    // A reset starts the frames again like a load: the same reply, and the
    // frames before it carry the old load.
    try {
      std::int64_t seq = 0;
      if (method == "backend.reset") {
        decode_reset(request.params);
        seq = backend_.reset();
      } else {
        seq = backend_.load_state(decode_load_state(request.params).path);
      }
      schedule_.clear();
      batch_owners_.clear();
      sent_mask_.reset();
      rebase_pacing();
      for (auto& other : clients_) {
        for (FrameProbe& probe : other->probes) {
          reset_probe_state(probe);
        }
        other->sent_results.forget_all();
        other->last_every_frame.reset();
      }
      held_for_input_ = method == "backend.reset";
      loads_++;
      return load_state_result(seq, loads_);
    } catch (const BackendError& error) {
      throw backend_error(error);
    }
  }
  if (method == "submit") {
    const SubmitParams submit = decode_submit(request.params);
    refuse_switch_input(submit);
    const double now = clock_.now_ms();
    keep_awake_.input(now);
    last_client_input_ms_ = now;
    batch_owners_.emplace_back(submit.batch_id, client.number);
    if (backend_.info().timing == Timing::kLive) {
      live_schedule_.submit(submit.batch_id, submit.commands, now,
                            submit.start_at_t_ms);
      return submit_result(submit.batch_id, backend_.seq());
    }
    std::int64_t target_seq = backend_.seq();
    if (submit.start_at_t_ms && *submit.start_at_t_ms > game_ms()) {
      const double delta_ms = *submit.start_at_t_ms - game_ms();
      target_seq +=
          std::llround(delta_ms * backend_.info().frame_rate / 1000.0);
    }
    const std::int64_t start =
        schedule_.submit(submit.batch_id, submit.commands, target_seq);
    held_for_input_ = false;
    return submit_result(submit.batch_id, start);
  }
  const CancelParams cancel = decode_cancel(request.params);
  const double now = clock_.now_ms();
  keep_awake_.input(now);
  last_client_input_ms_ = now;
  if (!cancel.then) {
    clear_input();
    return cancel_result(backend_.seq());
  }
  refuse_switch_input(*cancel.then);
  replace_input();
  batch_owners_.emplace_back(cancel.then->batch_id, client.number);
  if (backend_.info().timing == Timing::kLive) {
    live_schedule_.submit(cancel.then->batch_id, cancel.then->commands,
                          clock_.now_ms(), cancel.then->start_at_t_ms);
  } else {
    std::int64_t target_seq = backend_.seq();
    if (cancel.then->start_at_t_ms && *cancel.then->start_at_t_ms > game_ms()) {
      const double delta_ms = *cancel.then->start_at_t_ms - game_ms();
      target_seq +=
          std::llround(delta_ms * backend_.info().frame_rate / 1000.0);
    }
    schedule_.submit(cancel.then->batch_id, cancel.then->commands, target_seq);
  }
  return cancel_result(backend_.seq());
}

void Server::send(ClientConnection& client, const pa::JsonValue& message) {
  if (!client.socket.valid()) {
    return;
  }
  log("out", message, client.number);
  if (!client.socket.send_all(to_line(message) + "\n")) {
    drop_client(client, "send failed");
  }
}

namespace {

bool is_frame(const pa::JsonValue& message) {
  const pa::JsonObject* object = message.to_object();
  const std::string* method =
      object == nullptr ? nullptr : object->get_string("method");
  return method != nullptr && *method == "frame";
}

void write_line(pa::FileIO& file, const std::string& line) {
  file.write(line);
  file.flush();
}

}  // namespace

// An attached run's lines, and the daemon's own while it is attached, go to
// its log; a session's log takes neither the run's lines nor any frame.
void Server::log(const char* dir, const pa::JsonValue& message,
                 std::optional<int> conn,
                 const std::optional<std::string>& owner) {
  const bool to_run = run_ && run_->log.is_open() &&
                      (!conn.has_value() || *conn == run_->conn);
  const bool run_line = run_ && conn.has_value() && *conn == run_->conn;
  const bool to_main =
      wire_log_.is_open() &&
      !(options_.session_log && (run_line || is_frame(message)));
  if (!to_run && !to_main) {
    return;
  }
  const std::string line =
      to_line(wire_log_line(dir, clock_.now_ms(), message.clone(), conn,
                            owner)) +
      "\n";
  if (to_run) {
    write_line(run_->log, line);
  }
  if (to_main) {
    write_line(wire_log_, line);
  }
}

}  // namespace gamepilot
