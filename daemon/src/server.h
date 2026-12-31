// The v1 JSON-RPC server and the frame loop. With a lockstep backend (mGBA) it
// is the daemon's one thread: between two emulator frames it serves the
// client; at each frame boundary it sets keys, steps the backend one frame,
// runs the subscribed probes on that frame and sends the results that changed
// since the client's previous frame. With a live backend (the Switch) it is the
// server thread of two: it takes each captured frame from the backend's ring,
// probes it the same way, and hands timed key segments to the controller when
// they are due. The slow probes are read on a thread of their own
// (read_thread.h).
//
// Any number of clients (up to kMaxClients). Each has its own probes,
// templates, point maps and frames; reads are served to all of them. Input
// (submit, cancel, backend.load_state) needs the input lease (input_lease.h):
// one connection at a time drives, the others watch or are refused.
//
// With a watch page (ServerOptions::watch, server_watch.cpp) the loop also
// serves its HTTP connections: the frame, the probes and the health from here,
// the plan and log the program sends as notifications, and Stop. With a run
// folder it keeps the notes there (run_journal.h) and, with `record`, records
// the run's frames on the stream's worker (frame_stream.h). With keep-awake
// on it presses a harmless key after a long idle (keep_awake.h). A view-only
// backend (view_backend.h) gets no input at all: the page also shows its
// picture's state and, with `tail_log`, another program's log.

#pragma once

#include <atomic>
#include <cstdint>
#include <deque>
#include <functional>
#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "Common/Cpp/Filesystem/FileIO.h"
#include "backend.h"
#include "clock.h"
#include "frame_stream.h"
#include "input_lease.h"
#include "input_record.h"
#include "keep_awake.h"
#include "log_tail.h"
#include "live_schedule.h"
#include "net.h"
#include "point_map_store.h"
#include "probe_evaluation.h"
#include "read_thread.h"
#include "rpc.h"
#include "run_journal.h"
#include "schedule.h"
#include "sent_results.h"
#include "template_store.h"
#include "watch_registry.h"
#include "watch_server.h"

namespace gamepilot {

// A lockstep server this far behind its frame clock does not catch up: pacing
// restarts from now. Up to it, late frames run at once, so a wait that starts
// late can be over this much early.
inline constexpr double kMaxLagMs = 250;

// How frames are recorded into `run_folder/frames`:
//   kOff      no frames written
//   kAlways   1 frame/sec plus marks for the whole daemon lifetime
//   kOnInput  1 frame/sec only while a client drives (holds the lease or
//             within the post-input tail), so idle hand sessions write nothing
enum class RecordMode { kOff, kAlways, kOnInput };

struct ServerOptions {
  std::uint16_t port = 47900;
  bool fast =
      false;  // step as fast as the backend goes instead of at its frame rate
  // A lockstep backend steps `speed` times its frame rate (ignored with
  // `fast`); frame and batch_done t_ms stay game time (server.cpp).
  double speed = 1;
  std::string log_path;               // wire log; empty = none
  std::string ocr_model;              // core.ocr@1's model folder; empty = none
  // The log is a session's (--session-log, v1.29): no frame notifications, no
  // attached run's lines (they go to its own folder).
  bool session_log = false;
  std::optional<WatchOptions> watch;  // the watch page; none = off
  StreamOptions stream;               // its live frame
  // With a watch page: the registry folder its entry goes to (empty = none),
  // and what the entry says about the run.
  std::string registry;
  std::string checkpoint;
  // The run's folder: its notes (run_journal.h), inputs.tsv (input_record.h)
  // and recorded frames go there; empty = none.
  std::string run_folder;
  RecordMode record = RecordMode::kOff;  // record frames into run_folder/frames
  std::int64_t record_max_bytes = 0;     // hard byte cap on frames; 0 = none
  double record_every_ms = 1000;         // a recorded frame this often
  int record_width = 640;                // and this wide
  double record_input_tail_ms = 5000;    // kOnInput: tail after last input
  double record_lease_idle_ms = 300000;  // kOnInput: max idle while leased
  KeepAwakeOptions keepawake;
  // A view-only source's registry name and label (watch_registry.h).
  std::string name;
  std::string source;
  // With a watch page: another program's log whose new lines go to the
  // page's log (log_tail.h); empty = none.
  std::string tail_log;
};

// Connections served at once; one more is refused.
constexpr std::size_t kMaxClients = 16;

// One client's connection and what it set up on it.
struct ClientConnection {
  int number = 0;  // from 1, in the order connections came
  Socket socket;
  LineBuffer lines;
  std::optional<std::string> name;  // from its hello
  std::vector<FrameProbe> probes;
  // Results sent since its last subscribe or a load: a frame sends only the
  // ones that changed, the first frame after either sends all.
  SentResults sent_results;
  // Last frame delivered while this client had an `every` probe subscribed,
  // to emit a `gap` notification when seq skips.
  std::optional<FrameStamp> last_every_frame;
  TemplateStore templates;
  PointMapStore point_maps;
};

// A run attached to the daemon by its connection's hello (v1.29, protocol/v1
// "Run records"): its wire log lines, notes and frames go to its folder until
// that connection closes.
struct RunScope {
  int conn = 0;
  std::string folder;
  RecordMode record = RecordMode::kOff;
  pa::FileIO log;
  std::optional<RunJournal> journal;
  std::optional<InputRecord> inputs;
};

// What the watch page costs the frame loop, reported with the frame rate.
struct WatchCost {
  std::int64_t frames_encoded = 0;
  std::int64_t frame_bytes = 0;  // all frames encoded, in bytes
  // Encoding /frame, sending events and handing frames to the stream (whose
  // encoding is on its own thread and reported by it).
  double ms = 0;
};

class Server {
 public:
  // `clock` is the daemon's single clock: live backends stamp frames on it,
  // and the server stamps batch ends, wire log entries, and leases on it so
  // frame and batch_done timestamps are directly comparable.
  Server(Backend& backend, ServerOptions options, const Clock& clock);

  // Serves until `stop` turns true. Throws BackendError if the backend fails
  // mid-frame.
  void run(const std::atomic<bool>& stop);

  // The program's port (`options.port`, or the one picked for 0).
  std::uint16_t port() const { return local_port(listener_); }
  // The watch page's port, or 0 without one.
  std::uint16_t watch_port() const;
  // Stop's token on the watch page, empty without one.
  std::string watch_token() const;

 private:
  void run_lockstep(const std::atomic<bool>& stop);
  double game_ms() const;
  void keep_awake();
  bool batch_pending() const;
  void send_batch_done(const std::string& batch_id, std::int64_t seq,
                       double t_ms);
  void run_live(const std::atomic<bool>& stop);
  void log_batch_dispatch(const KeySegment& segment, double dispatch_ms);
  void serve_network(int timeout_ms);
  void accept_pending();
  void read_client(ClientConnection& client);
  void drop_client(ClientConnection& client, const char* reason);
  void handle_line(ClientConnection& client, const std::string& line);
  std::optional<std::string> take_lease(ClientConnection& client,
                                        const std::string& method);
  void clear_input();
  void replace_input();
  // Runs a board call whose failure must not end the daemon: logs it.
  static void try_backend(const char* what, const std::function<void()>& call);
  // Throws switch_button_refusal() when a press names a Switch-only button,
  // or switch_stick_refusal() when it tilts a stick, and the backend is not
  // the Switch.
  void refuse_switch_input(const SubmitParams& submit) const;
  // The connection whose probes the watch page shows: the oldest with any.
  const ClientConnection* watched_client() const;
  DaemonStatus status() const;
  void send_probe_results(std::int64_t seq, double t_ms);
  pa::JsonObject dispatch(ClientConnection& client, const Request& request);
  pa::JsonObject dispatch_probes(ClientConnection& client,
                                 const Request& request);
  pa::JsonObject dispatch_input(ClientConnection& client,
                                const Request& request);
  void send(ClientConnection& client, const pa::JsonValue& message);
  void log(const char* dir, const pa::JsonValue& message,
           std::optional<int> conn = std::nullopt,
           const std::optional<std::string>& owner = std::nullopt);
  void step_frame();
  void rebase_pacing();

  // Runs attached by hello (run_scope.cpp).
  void attach_run(ClientConnection& client, const Request& request);
  void start_run(int conn, const HelloRun& run);
  void end_run();
  // Frames into `folder`/frames by `mode`, or none: the daemon's own
  // recording, or an attached run's in its place.
  void record_frames(const std::string& folder, RecordMode mode);
  RecordMode record_mode() const;
  // Where inputs.tsv and the watch notes go: the attached run's, else the
  // daemon's own; null for none.
  InputRecord* inputs();
  RunJournal* notes();
  pa::JsonObject set_viewport(const pa::JsonObject& params);

  // The watch page (server_watch.cpp).
  void start_watch();
  void update_registry(const std::string& run_folder,
                       const std::string& checkpoint,
                       std::int64_t started_ms);
  bool take_watch_note(const pa::JsonValue& message);
  bool stop_program();
  WatchFrame watch_frame();
  void offer_stream_frame();
  void watch_tick();
  void show_source();
  void tail_log();
  FrameStream* stream();
  void update_recording_active();
  void note_plan(const pa::JsonObject& plan);
  void mark_failure();
  void show_probes(
      std::int64_t seq, const std::vector<FrameProbe>& probes,
      const std::vector<std::pair<std::string, ProbeResult>>& results);

  Backend& backend_;
  ServerOptions options_;
  OcrModelFolder ocr_model_;
  const Clock& clock_;
  Socket listener_;
  std::vector<std::unique_ptr<ClientConnection>> clients_;
  ReadThread read_thread_;
  int connections_ = 0;  // connections accepted so far
  pa::FileIO wire_log_;

  InputLease lease_;
  // Submitted batches not yet done, in order: id and connection number, so
  // each batch_done goes to the client that submitted it.
  std::deque<std::pair<std::string, int>> batch_owners_;
  InputSchedule schedule_;      // lockstep
  LiveSchedule live_schedule_;  // live
  std::optional<KeyMask> sent_mask_;

  // The server loop's heartbeat: the last frame it handled and when it last
  // went round.
  ThreadBeat beat_{"server", 0, 0};

  double pace_base_ms_ = 0;
  std::int64_t pace_base_seq_ = 0;
  std::int64_t frames_stepped_ = 0;
  double game_zero_ms_ = 0;
  std::int64_t loads_ = 0;  // successful backend.load_state calls
  // After backend.reset, no frame is stepped until the next submit (or a
  // cancel, a load, the holder gone), so that batch starts on the reset's
  // own frame for frame-accurate startup timing.
  bool held_for_input_ = false;
  // A client asked the daemon to shut down (the shutdown method): the server
  // loop ends after the reply, as on SIGTERM.
  bool shutdown_ = false;

  std::unique_ptr<WatchServer> watch_;
  std::optional<RegistryFile> registry_entry_;  // while the page is up
  std::int64_t watch_started_ms_ = 0;  // daemon start time for idle registry
  cv::Mat probed_frame_;  // the frame the probes last ran on
  std::int64_t probed_seq_ = -1;
  WatchFrame frame_shown_;  // the last frame sent to the page
  double frame_shown_ms_ = -1e9;
  double probes_shown_ms_ = -1e9;
  bool probes_shown_ = false;  // the page shows a non-empty probe list
  double status_shown_ms_ = -1e9;
  WatchCost watch_cost_;
  std::optional<SourceStatus> source_shown_;
  cv::Size info_shown_;  // the frame size the page's `info` gives
  double source_checked_ms_ = -1e9;
  std::optional<LogTail> log_tail_;
  double log_polled_ms_ = -1e9;

  double clock_zero_unix_ms_ = 0;  // Unix ms at the daemon clock's 0
  std::unique_ptr<RunScope> run_;    // the attached run, if any
  std::optional<RunJournal> journal_;  // with a run folder
  std::optional<InputRecord> input_record_;  // with a run folder
  double last_client_input_ms_ = -1e9;
  // The stream's worker for recording when there is no watch page.
  std::unique_ptr<FrameStream> record_stream_;
  PlanStep step_;  // the plan's current event, for recorded frames
  double failure_marked_ms_ = -1e9;
  KeepAwake keep_awake_;
};

}  // namespace gamepilot
