(** The daemon for one checkpoint run: started with its wire log in the run's
    folder, stopped (the shutdown method, else SIGTERM) after the run. One
    daemon per run gives each run its own wire log, which
    [gamepilot replay checkpoint] replays as it is. Port 0 lets the daemon pick
    a free one; [t] has the ports it bound, read from its output. *)

type t = {
  pid : int;
  out_file : string;
  port : int;  (** the program's, as bound *)
  watch_port : int option;  (** the watch page's, as bound *)
  claim : Console_claim.Claim.held option;
      (** the console's claim it runs under; none for a dry run *)
}
(** A running daemon process and the ports it bound. *)

(** Where the Switch's frames come from: the capture card, or a recorded video
    (a dry run). *)
type frames =
  | Capture of {
      device : string;  (** Live capture card device name or index. *)
      fourcc : string option;
          (** Optional 4-character pixel format for [--capture-fourcc]. *)
    }  (** Live capture card, with an optional FourCC pixel format. *)
  | Replay of string  (** Recorded video file path (dry run). *)

(** What the daemon drives: mGBA through its bridge, or the Switch through the
    controller board's serial port and the capture card (names as
    [gamepilot switch-devices] prints them). With no serial port the daemon
    sends the presses to its fake board: a dry run. *)
type backend =
  | Mgba of { port : int }  (** mGBA bridge on TCP [port]. *)
  | Switch of { serial : string option; frames : frames }

type attached = {
  slot : Run_slot.handle;  (** Run slot held on the console. *)
  port : int;  (** Session daemon's RPC port. *)
  watch_port : int option;  (** Session daemon's watch page port. *)
  watch_token : string option;  (** Session daemon's Stop token. *)
}
(** An attached run slot on a console's persistent watch session daemon. *)

type target
(** What a run drives: a backend with a held claim, an attached session slot, or
    a dry run with no console hold. *)

val claimed : Console_claim.Claim.held -> backend -> target
(** The backend of a console whose claim is held. *)

val attached : attached -> backend -> target
(** The backend of a Switch console attached to its persistent watch session. *)

val dry_run : frames -> target
(** A Switch with no controller board: the frames, presses to the daemon's fake
    board. *)

val target_backend : target -> backend
(** The backend the target drives. *)

val target_claim : target -> Console_claim.Claim.held option
(** The held console claim, or [None] for an attached session or a dry run. *)

val target_session : target -> attached option
(** The attached console session, or [None] for a per-run daemon or dry run. *)

val stop_asked : target -> bool
(** Whether anyone asked the console's holder or run slot to stop; never for a
    dry run. *)

val ask_stop : target -> owner:string -> unit
(** Records a stop request on the target's claim or run slot as [owner]; a no-op
    for a dry run. *)

val backend_args : backend -> string list
(** The daemon's [--backend] flags for it. *)

type watch = {
  listen : string;
      (** The address it binds: [127.0.0.1] unless the user opened it to the
          LAN. *)
  port : int;  (** 0: any free port. *)
  token : string;  (** Stop's (Watch_urls.new_token), the same for a series. *)
  registry : string;  (** The watch registry folder ($GAMEPILOT_RUNS/.watch). *)
}
(** Watch-page server configuration passed to the daemon. *)

val frames_args : frames -> string list
(** [--capture DEVICE] (with optional [--capture-fourcc FOURCC]) or
    [--replay VIDEO]. *)

val viewport_args : backend -> string option -> string list
(** The Switch daemon's --viewport, when there is one; mGBA's frame is the
    picture. *)

val ocr_args : unit -> string list
(** [--ocr-model DIR], the model of the daemon's [core.ocr@1] probe:
    [$GAMEPILOT_OCR_MODEL]; none when it is unset or empty, and the daemon then
    refuses that probe. *)

val session_folder : log_dir:string -> string -> string
(** [log_dir/gamepilot-NAME], made if missing: a session's own folder for its
    wire log and daemon output, so its run folder (the output's folder) is its
    own. Sessions that share a folder share the daemon's watch log and frames,
    and the hub shows one console's screen for both. *)

val start :
  ?watch:watch ->
  ?flags:string list ->
  daemon:string ->
  target:target ->
  port:int ->
  wire_log:string ->
  out_file:string ->
  checkpoint:string ->
  unit ->
  (t, string) result
(** The daemon started and ready (its ports read from its output), keeping the
    run's notes and, when recording, its frames in the run folder. [flags] are
    the user's --record, --no-record and --keepawake, as given. The claim
    records the daemon once it is ready. *)

val stop : t -> unit
(** Asks the daemon to shut down (the [shutdown] method: every button released),
    waits up to 5 s for it to exit, else SIGTERM, then SIGKILL after 5 s more;
    the claim no longer names it. *)

val wait : ?until:(unit -> bool) -> t -> unit
(** Waits until the daemon exits, stopping it cleanly on SIGINT or SIGTERM, or
    once [until] (polled, default never) says so. *)
