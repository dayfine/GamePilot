(** The effect set programs may use. Programs call these functions and never
    touch I/O; a handler (real daemon client, replay of a wire log, later a
    simulator) answers them. Every op is direct style: it returns when the
    handler has the answer. *)

module Camera_place = Camera_place_effects
(** Reading the camera's place beside a walk. *)

type measurements = Wire.frame
(** The latest numbers from the subscribed probes, one per frame: every
    subscribed probe's latest result, also those the frame did not repeat. *)

type template_hash = string
(** An uploaded template as the daemon names it: the lowercase hex SHA-256 of
    its PNG bytes. A [core.template_match@1] probe spec takes it
    ([Wire.template_match_probe]); it is valid for the rest of the connection.
*)

(** Outcome of {!await}. *)
type awaited =
  | Holds of measurements  (** the first frame on which the predicate held *)
  | Timeout  (** the timeout expired before the predicate held *)

(** How a {!race} ended. *)
type raced =
  | Finished of Wire.batch_done  (** the batch ran to its end *)
  | Stopped of measurements
      (** the first frame on which the stop reader held; the batch was cancelled
          ({!race}) or replaced ({!race_then}) *)

(** How a {!race_swap}'s first batch ended. *)
type raced_to_swap =
  | Ended of raced  (** as a {!race}'s: it ran out, or was stopped *)
  | Swap_due of measurements
      (** the first frame on which the swap reader held; the batch runs on *)

exception Rpc_error of Wire.error
(** The daemon answered a request with an error. A refused set of
    {!with_sampled_probes} raises it once, at the next wait on the game,
    {!queue} or sampled call, never from a save; every batch is cancelled first,
    so no stick stays held. *)

exception Disconnected of string
(** The handler lost its source of frames (socket closed, end of log, capture
    stalled: [Session.capture_stall_ms]). *)

exception Stop_requested of string
(** The run is to stop, for this reason: Stop on the watch page, every button
    released by then, or {!stop_when}, with no such promise. Raised at the next
    wait on the game ({!submit}, {!race}, {!await}); saves are not waits, so the
    failure path may still save. [Printexc.to_string] gives the reason alone. *)

(** {1 Effects} *)

type _ Effect.t +=
  | Submit : Wire.command list -> Wire.batch_done Effect.t
        (** {!submit}: queues one batch and waits for its [batch_done]. *)
  | Submit_at : float * Wire.command list -> Wire.batch_done Effect.t
        (** {!submit_at}: queues one batch starting no earlier than the given
            [start_at_t_ms] on the daemon clock (protocol v1.21). *)
  | Await : (measurements -> bool) * int -> awaited Effect.t
        (** {!await}: waits for a frame matching a predicate up to a timeout. *)
  | Race : Wire.command list * (measurements -> bool) -> raced Effect.t
        (** {!race}: runs a batch while watching a stop predicate. *)
  | Race_held : Wire.command list * (measurements -> bool) -> raced Effect.t
        (** {!race_then}'s first half: as [Race], but a stopped batch runs on
            until the [Replace] that follows. Programs call {!race_then}. *)
  | Replace : Wire.command list -> Wire.batch_done Effect.t
        (** {!race_then}'s second half: the held batch's queued commands are
            dropped with no release and these run in their place; with none
            held, a plain [Submit]. Programs call {!race_then}. *)
  | Race_to_swap : {
      commands : Wire.command list;
      stop : measurements -> bool;
      swap : measurements -> bool;
    }
      -> raced_to_swap Effect.t
        (** {!race_swap}'s first half: as [Race], but a frame on which only
            [swap] holds leaves the batch running until the [Race_swapped] that
            follows. Programs call {!race_swap}. *)
  | Race_swapped : {
      commands : Wire.command list;
      stop : measurements -> bool;
      swap : measurements -> bool;
    }
      -> raced_to_swap Effect.t
        (** {!race_swap}'s second half: the held batch's queued commands are
            dropped with no release, and these run in their place, as in
            [Race_to_swap]; with none held, a plain [Race_to_swap]. Programs
            call {!race_swap} or {!race_to_swap}. *)
  | Release_held : unit Effect.t
        (** Cancels the held batch, a release; nothing with none held, or once
            the daemon sent a [stop], which released it. {!race_swap} performs
            it when its [then_] raises. *)
  | Queue : Wire.command list -> unit Effect.t
        (** {!queue}: queues commands without waiting for completion. *)
  | Now : float Effect.t  (** {!now}: reads the current clock in ms. *)
  | Read : measurements option Effect.t
        (** {!read}: reads the latest frame's probe results, if any. *)
  | Take_gaps : Wire.gap list Effect.t
        (** {!take_gaps}: drains and returns any [gap] notifications received
            under [delivery: "every"] since the previous call. *)
  | Renew_lease : int option -> unit Effect.t
        (** {!renew_lease}: renews the connection's input lease without sending
            controller input, suppressing keep-awake during long read-only
            waits. *)
  | Load_state : string -> int Effect.t
        (** {!load_state}: loads a save state file and returns its seq. *)
  | Reset : int Effect.t  (** {!reset}: resets the emulator and returns seq. *)
  | Save_state : string -> int Effect.t
        (** {!save_state}: writes a save state file and returns its seq. *)
  | Save_frame : string -> int Effect.t
        (** {!save_frame}: writes the current frame PNG and returns its seq. *)
  | Upload_template : string -> template_hash Effect.t
        (** {!upload_template}: uploads a PNG template and returns its hash. *)
  | Subscribe : Wire.probe_spec list -> string list Effect.t
        (** {!subscribe}: subscribes probes and returns their ids. *)
  | Unsubscribe : string list -> string list Effect.t
        (** {!unsubscribe}: unsubscribes probe ids and returns removed ids. *)
  | Sample : { probes : Wire.probe_spec list; rest_ms : float } -> unit Effect.t
        (** {!with_sampled_probes}: starts it. *)
  | End_sample : unit Effect.t  (** {!with_sampled_probes}: ends it. *)
  | Show_plan : Wire.Watch.plan -> unit Effect.t
        (** {!show_plan}: publishes the watch page's plan summary. *)
  | Show_log : string -> unit Effect.t
        (** {!show_log}: appends one line to the watch page's log. *)
  | Show_run : Wire.Watch_run.t -> unit Effect.t
        (** {!show_run}: publishes the checkpoint chain and trial state. *)
  | Show_counters : Wire.Watch.counter list -> unit Effect.t
        (** {!show_counters}: updates the watch page's live counters card. *)
  | Show_boxes : Wire.Watch.boxes -> unit Effect.t
        (** {!show_boxes}: what the program sees, drawn on the watch page. *)

(** {1 Ops} *)

val submit : Wire.command list -> Wire.batch_done
(** Queues one batch and returns when its [batch_done] arrives. *)

val submit_at : start_at_t_ms:float -> Wire.command list -> Wire.batch_done
(** Queues one batch starting no earlier than [start_at_t_ms] on the daemon
    clock (protocol v1.21) and returns when its [batch_done] arrives. *)

val await : timeout_ms:int -> (measurements -> bool) -> awaited
(** Returns [Holds m] for the first frame [m] (the latest one included) on which
    the predicate holds, or [Timeout] once a frame is more than [timeout_ms]
    later than [now ()] at the call. *)

val race : Wire.command list -> stop:(measurements -> bool) -> raced
(** Queues one batch and watches the frames while it runs: [Finished done] when
    its [batch_done] arrives first, or [Stopped m] for the first frame [m]
    received after the submit on which [stop] holds. A stop cancels the batch
    (queued commands dropped, buttons released) before returning. *)

val race_then :
  Wire.command list ->
  stop:(measurements -> bool) ->
  then_:(measurements -> Wire.command list) ->
  raced
(** As {!race}, but on a stop the queued commands are dropped with no release
    and [then_ m] runs in their place (protocol v1.15), so a button both hold
    stays held, as the fork's command dispatched over a running one. Returns
    [Stopped m] once that batch is done; [then_] may perform effects. *)

val race_swap :
  Wire.command list ->
  stop:(measurements -> bool) ->
  swap:(measurements -> bool) ->
  then_:(measurements -> Wire.command list) ->
  raced
(** As {!race}, but once, on the first frame [m] on which [swap] holds and
    [stop] does not, [then_ m] replaces the queued commands with no release; if
    it raises, they are cancelled. Keep it quick: of the frames that come
    meanwhile, [stop] sees only the latest. Wrap the call in {!with_probes}. *)

val race_to_swap :
  Wire.command list ->
  stop:(measurements -> bool) ->
  swap:(measurements -> bool) ->
  raced_to_swap
(** One link of a chain of {!race_swap}s: on [Swap_due] the batch runs on until
    the next of these, which takes its place with no release. A program that
    sends none lets the last batch run out. {!within_time} cuts none of them, so
    [stop] or [swap] must bound how long the chain goes on. *)

val queue : Wire.command list -> unit
(** As {!submit}, but returns once the daemon accepted the batch, not at its
    end; its [batch_done] is dropped. A button held from its end into the next
    batch's start stays held, as the fork's commands queued on the controller
    (NintendoSwitch_Commands_PushButtons.h). A stop's cancel drops it. *)

val now : unit -> float
(** Daemon clock in ms: the [t_ms] of the newest frame or [batch_done] seen. *)

val read : unit -> measurements option
(** The latest frame, if any arrived since subscribing. *)

val take_gaps : unit -> Wire.gap list
(** Drains and returns any [gap] notifications received since the last call (or
    since the last [load_state] / [reset]), in arrival order. *)

val renew_lease : ?ttl_ms:int -> unit -> unit
(** Renews the connection's input lease via [lease.acquire] without sending
    controller input, keeping the lease active and suppressing keep-awake during
    long read-only waits. Uses the session's configured TTL when [ttl_ms] is
    omitted. *)

(** {1 Setup ops} *)

val load_state : string -> int
(** Loads a save state; returns the frame [seq] after loading. *)

val reset : unit -> int
(** Power-cycles the machine (mGBA only) and returns the frame [seq] after it,
    from which frames count again. The game boots from its save, so presses
    timed from here land on the same frames from every start state: the RNG
    programs' hard reset. *)

val save_state : string -> int
(** Saves the emulator's state to the path; returns the frame [seq] saved. A
    dev-loop op (the checkpoint runner saves a passing checkpoint's end as the
    next one's start), not one a program's steps use. *)

val save_frame : string -> int
(** Writes the current frame to the path as a PNG; returns its [seq]. The
    checkpoint runner's failure frame. *)

val with_run_folder : string -> (unit -> 'a) -> 'a
(** [with_run_folder dir f] runs [f] with [dir] as the run folder that
    {!save_run_frame} writes to, also when [f] raises. The runner calls it
    around a run that keeps a folder (Run_record). *)

val save_run_frame : string -> unit
(** [save_run_frame name] writes the current frame into the run folder as
    [name]: a step keeps the frame it judged (the Mail Glitch's proofs). Outside
    {!with_run_folder} (tests, ctl) it does nothing; a refusal (an older daemon)
    is skipped. *)

val kept_frame_prefix : string
(** ["kept-"]: the start of the name of every frame {!keep_run_frame} keeps. The
    run record lists them in run.json and copies them to the kept folder
    ($GAMEPILOT_KEPT), which outlives the run folder's 30-day cleanup. *)

val keep_run_frame : string -> string option
(** [keep_run_frame stem] writes the current frame into the run folder as
    [kept-<stem>-<n>.png] ([n] from 1 per stem) and returns its path: a frame
    the run must never lose (a shiny). [None] outside {!with_run_folder} or when
    the daemon refuses the save. *)

val upload_template : string -> template_hash
(** [upload_template png] registers a template from a PNG file's bytes and
    returns its hash. The handler sends each distinct PNG once per connection:
    uploading the same bytes again returns the first hash without a request. *)

val subscribe : Wire.probe_spec list -> string list
(** Subscribes probes; returns the subscribed ids once a frame carried their
    first results (or after a second without one), so a reader that starts right
    after it reads them. *)

val unsubscribe : string list -> string list
(** Stops measuring these probes; returns the ids that were subscribed. The
    latest frame ({!read}) drops their results too. *)

val with_probes : Wire.probe_spec list -> (unit -> 'a) -> 'a
(** [with_probes probes f] subscribes [probes], runs [f] and unsubscribes them,
    also when [f] raises (unless the connection is gone), so a phase pays only
    for what it reads. Calls nest: a probe an enclosing call holds is left to
    it, so one of an open {!with_sampled_probes} gets sampled results only. *)

val with_sampled_probes :
  rest_ms:float -> Wire.probe_spec list -> (unit -> 'a) -> 'a
(** {!with_probes} for probes too slow to read on every picture: read on one or
    two, then not for [rest_ms], also during a race. One set at a time, inside a
    {!with_probes}; a next call with the same probes goes on where this one was,
    with its own [rest_ms]. A refused set raises {!Rpc_error}. *)

val within_time : limit_ms:int -> (unit -> 'a) -> 'a option
(** [within_time ~limit_ms f] is [Some] [f]'s result, or [None] when [f] waits
    on the game more than [limit_ms] after its first such wait ({!now}'s clock):
    that wait is not sent and [f] unwinds as from a raise. The engine's
    per-event time limit. *)

val outside_time_limit : (unit -> 'a) -> 'a
(** [f]'s result, its time not counted by any {!within_time} around the call:
    none cuts [f], and each goes on after it with the time it had left. For what
    a cut would lose, a shiny's battle; [f] needs a bound of its own. *)

val stop_when : (measurements -> string option) -> (unit -> 'a) -> 'a
(** [f]'s result, but once a frame gives a reason, [f]'s next wait on the game
    or {!queue} raises {!Stop_requested} with it and sends nothing. {!await},
    {!race}, {!race_swap} and {!race_to_swap} end at that frame; any other batch
    already sent runs out, a {!race_then}'s follow-up too. *)

(** {1 Watch page}

    What the program shows on the watch page beside the video. Neither waits for
    an answer nor goes into the wire log. *)

val show_plan : Wire.Watch.plan -> unit
(** The checkpoint's events and their states, all of them each time. *)

val show_log : string -> unit
(** One story log line. *)

val show_run : Wire.Watch_run.t -> unit
(** The chain of checkpoints and the current one's trials. *)

val show_counters : Wire.Watch.counter list -> unit
(** Live key-value counters shown in the watch page's Counters card. *)

val show_boxes : Wire.Watch.boxes -> unit
(** What the program sees, as labelled boxes over the watch page's live frame,
    in place of the last ones; one with a NaN or infinite coordinate is left
    out. Display only, and nothing on a daemon older than the note. Perform it
    after the sticks a look decided, so that they never wait for it. *)

(** {1 Helpers for readers} *)

val probe : measurements -> string -> Wire.probe_result option
(** Looks up one probe's latest result by id in [measurements]. *)
