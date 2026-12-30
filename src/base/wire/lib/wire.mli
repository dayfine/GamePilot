(** Wire protocol v1.27 (protocol/v1): message types and their JSON codec.

    The codec lives in one module per message family ([Command], [Probe],
    [Probe_result], [Backend], [Jsonrpc], [Jsonrpc_call],
    [Jsonrpc_notification], [Wire_log], [Probe_images]); this module re-exports
    it. Every decoder ([*_of_json], {!message_of_string}) returns [Error] with a
    message naming the offending field on JSON that does not match the protocol.

    One JSON object per line. The golden files in [protocol/v1] are the spec;
    [test/test_wire.ml] decodes and re-encodes every one of them. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a message, or a result or notification's part. *)

(** {1 Values} *)

(** A controller button a command presses ({!Command.button}). *)
type button = Command.button =
  | A
  | B
  | Select
  | Start
  | Right
  | Left
  | Up
  | Down
  | R
  | L
  | Home
  | X
  | Y
  | ZL
  | ZR
  | Plus
  | Minus
  | LStick
  | RStick

val all_buttons : button list
(** Every button, in the daemon's bit order (protocol/v1). *)

val string_of_button : button -> string
(** The button's name on the wire, the constructor's own (["ZL"]). *)

val button_of_string : string -> button option
(** The button a wire name stands for; [None] for an unknown name. *)

val switch_only : button -> bool
(** Buttons only the Switch backend takes: [Home], [X], [Y], [ZL], [ZR], [Plus],
    [Minus] and the stick clicks [LStick], [RStick]. The GBA's [Start] and
    [Select] are pressed on the Switch as Plus and Minus, as its GBA app maps
    them. *)

type stick = Command.stick
(** A stick's tilt (x, y) in -1..1: +x right, +y up (v1.12). *)

val stick : float -> float -> (stick, string) result
(** [stick x y]; an error when [x] or [y] is outside -1..1 or not a number. *)

(** One step of a [submit] batch, which the daemon runs in order. *)
type command = Command.command =
  | Press of {
      buttons : button list;
      left_stick : stick option;
      right_stick : stick option;
      hold_ms : int;
      cooldown_ms : int;
    }
      (** [buttons] held and the sticks tilted for [hold_ms], then all released
          and centred for [cooldown_ms]; a stick left out ([None]) is centred
          (sticks: v1.12, the Switch only). *)
  | Wait of { wait_ms : int }
      (** Presses nothing for [wait_ms], everything released. *)

val press :
  ?left_stick:stick ->
  ?right_stick:stick ->
  hold_ms:int ->
  cooldown_ms:int ->
  button list ->
  command
(** [press ~hold_ms ~cooldown_ms buttons] is a {!Press}; each stick is centred
    ([None]) unless given. Build presses with this rather than the record. *)

type box = Probe.box = { x : float; y : float; w : float; h : float }
(** Normalized, 0..1. A probe's box is relative to the game picture (the [hello]
    backend's [viewport]), not to the frame. *)

(** How often a probe's results reach the client: on [Every] captured frame,
    none skipped, or on the [Latest] when the client is ready. *)
type delivery = Probe.delivery = Every | Latest

type color_range = Probe.color_range = {
  min : int * int * int;
  max : int * int * int;
}
(** An inclusive (r, g, b) range, 0..255 per channel. *)

type probe_spec = Probe.probe_spec = {
  id : string;
  kind : string;
  box : box;
  delivery : delivery;
  template : string option;
      (** [core.template_match@1], [core.template_ncc@1] and [core.find@1] only:
          the hash [probe.upload_template] returned on this connection. *)
  ink : color_range option;
      (** [core.template_match@1] only: compare the masks of the pixels in this
          range instead of the colors. *)
  skip_seams : bool;
      (** [core.template_match@1] with [ink] only: leave out of the comparison
          the scaled template mask's seam pixels, which straddle two game
          pixels; [false] for every other probe. *)
  color_range : color_range option;  (** [core.color_count@1] only *)
  test : Line_shares.test;  (** [core.line_shares@1] only; else [[]] *)
  find : Blob_find.params option;  (** [core.find@1] only *)
  motion_flow : Motion_flow.params option;  (** [core.motion_flow@1] only *)
  keyframe : Keyframe_match.params option;  (** [core.keyframe_match@1] only *)
  camera_place : Camera_place.params option;  (** [core.camera_place@1] only *)
  upright_quads : Upright_quads.params option;
      (** [core.upright_quads@1] only *)
  ocr : Ocr.params option;  (** [core.ocr@1] only *)
  pixel_shifts : Pixel_shifts.params option;  (** [core.pixel_shifts@1] only *)
  scale : float option;
      (** [scale] on the wire, [None] is 1.0. [core.template_ncc@1]: the
          template's size, as a multiple of its size in frame pixels.
          [core.gray_pixels@1]: the pixels' size as a share of the box's game
          pixels, above 0 and at most 1. *)
}
(** [kind] is an open set, e.g. ["core.color_stats@1"]. Programs build specs
    with the constructors below. *)

val color_stats_probe : id:string -> box:box -> delivery:delivery -> probe_spec
(** [core.color_stats@1]: mean and stddev over [box]. A black screen is this
    probe with a reader's threshold; there is no daemon kind for it. *)

val template_match_probe :
  ?ink:color_range ->
  ?skip_seams:bool ->
  id:string ->
  box:box ->
  delivery:delivery ->
  template:string ->
  unit ->
  probe_spec
(** [core.template_match@1]: the best placement in [box] of an uploaded PNG in
    game pixels ({!upload_template_result_of_json}'s hash). [ink] compares
    in-range masks (score: the share that differ), so text matches whatever its
    colour; [skip_seams] (needs [ink]) only the scaled mask's whole pixels. *)

val template_ncc_probe :
  ?scale:float ->
  id:string ->
  box:box ->
  delivery:delivery ->
  template:string ->
  unit ->
  probe_spec
(** [core.template_ncc@1]: grayscale zero-mean normalized cross-correlation
    ([-1..1], higher is better) of an uploaded template inside [box], resized by
    [scale] (default 1.0; a far landmark seen nearer or farther). *)

val color_count_probe :
  id:string ->
  box:box ->
  delivery:delivery ->
  min:int * int * int ->
  max:int * int * int ->
  probe_spec
(** [core.color_count@1]: the share of [box]'s pixels whose every channel lies
    in [min..max] (inclusive), and their mean color. *)

module Line_shares = Line_shares
(** [core.line_shares@1]'s pixel test and result. *)

module Blob_find = Blob_find
(** [core.find@1]'s params and blobs. *)

module Motion_flow = Motion_flow
(** [core.motion_flow@1]'s params and optical-flow readings. *)

module Keyframe_match = Keyframe_match
(** [core.keyframe_match@1]'s params and per-reference fits. *)

module Camera_place = Camera_place
(** [core.camera_place@1]'s params and per-map cameras. *)

module Upright_quads = Upright_quads
(** [core.upright_quads@1]'s params and quads. *)

module Ocr = Ocr
(** [core.ocr@1]'s params and text. *)

module Pixel_shifts = Pixel_shifts
(** [core.pixel_shifts@1]'s params and shifts. *)

module Base64 = Base64
(** The base64 that [core.gray_pixels@1]'s pixels and uploaded templates and
    point maps travel in, for files that keep such pixels. *)

val line_shares_probe :
  id:string ->
  box:box ->
  delivery:delivery ->
  test:Line_shares.test ->
  (probe_spec, string) result
(** [core.line_shares@1]: the share of [box]'s pixels passing every comparison
    of [test], per row and per column of the box's frame pixels; [Error] for an
    empty test. *)

val find_probe :
  ?template:string ->
  id:string ->
  box:box ->
  delivery:delivery ->
  Blob_find.params ->
  probe_spec
(** [core.find@1]: the blobs in [box] that pass the params' filters, with the
    scores they ask for; [template] (an uploaded hash, used at its own size with
    its alpha) asks for each blob's [score]. *)

val gray_pixels_probe : id:string -> box:box -> delivery:delivery -> probe_spec
(** [core.gray_pixels@1]: [box]'s pixels as 8-bit grayscale (OpenCV [BGR2GRAY]),
    resized to game pixels, so a crop of them uploads as a template at its game
    size. Every frame carries [box.w * box.h] game pixels: keep the box small
    and subscribe it only while it is needed. *)

val scaled_gray_pixels_probe :
  scale:float ->
  id:string ->
  box:box ->
  delivery:delivery ->
  (probe_spec, string) result
(** {!gray_pixels_probe} with the pixels shrunk to [scale] of the box's game
    pixels (OpenCV [INTER_AREA]), each side rounded and at least 1: a wide box
    at a few kilobytes a frame. [Error] unless [scale] is above 0 and at most 1.
*)

val motion_flow_probe :
  ?scale:float ->
  ?grid:Motion_flow.grid ->
  ?min_dt_ms:float ->
  ?include_cells:bool ->
  id:string ->
  box:box ->
  delivery:delivery ->
  unit ->
  (probe_spec, string) result
(** [core.motion_flow@1]: grid phase-correlation optical flow over [box] between
    consecutive evaluated frames; [Error] if any setting is outside its allowed
    range. *)

val keyframe_match_probe :
  id:string ->
  box:box ->
  delivery:delivery ->
  Keyframe_match.params ->
  probe_spec
(** [core.keyframe_match@1]: the picture inside [box] less the params' excludes
    matched by SIFT features against each reference (uploaded template hashes),
    one fit per reference. *)

val camera_place_probe :
  id:string -> box:box -> delivery:delivery -> Camera_place.params -> probe_spec
(** [core.camera_place@1]: where the camera stands in each uploaded point map,
    from the picture inside [box] less the params' excludes. *)

val upright_quads_probe :
  id:string ->
  box:box ->
  delivery:delivery ->
  Upright_quads.params ->
  probe_spec
(** [core.upright_quads@1]: pale four-sided figures with upright sides near the
    params' line, inside [box]. *)

val ocr_probe :
  id:string -> box:box -> delivery:delivery -> Ocr.params -> probe_spec
(** [core.ocr@1]: the text of the one line in [box]. *)

val pixel_shifts_probe :
  id:string -> box:box -> delivery:delivery -> Pixel_shifts.params -> probe_spec
(** [core.pixel_shifts@1]: how far each part of the picture moved since an
    earlier one. The daemon refuses a [box] that is not the whole picture. *)

type rgb = Probe_result.rgb = { r : float; g : float; b : float }
(** A colour measured over many pixels, each channel on 0..255. *)

(** Decoded by the result's [kind] field, not by its shape. *)
type probe_result = Probe_result.probe_result =
  | Color_stats of { mean : rgb; stddev : rgb }  (** [core.color_stats@1] *)
  | Template_match of { score : float; x : float; y : float }
      (** [core.template_match@1]: [score] is the mean squared difference per
          pixel and channel over 255² (with ink, of the masks), 0 = identical,
          lower is better; [x], [y] the placement's top-left corner, normalized
          to the game picture. *)
  | Template_ncc of { score : float; x : float; y : float }
      (** [core.template_ncc@1]: [score] is the grayscale zero-mean normalized
          cross-correlation in [-1..1] (higher is better); [x], [y] the
          placement's top-left corner, normalized to the game picture. *)
  | Color_count of { fraction : float; mean : rgb option }
      (** [core.color_count@1]: pixels in range over pixels in the box, and the
          mean of those in range ([None] when there are none). *)
  | Line_shares of Line_shares.t
      (** [core.line_shares@1]: each row's and each column's share of the box's
          pixels passing the probe's test. *)
  | Find of { blobs : Blob_find.blob list }
      (** [core.find@1]: the blobs that passed the probe's filters, with the
          scores its params asked for; [[]] when none did. *)
  | Gray_pixels of { width : int; height : int; pixels : string }
      (** [core.gray_pixels@1]: the box's pixels as 8-bit grayscale in game
          pixels, row by row ([width * height] bytes). *)
  | Motion_flow of Motion_flow.t
      (** [core.motion_flow@1]: grid phase-correlation optical flow between
          consecutive evaluated frames. *)
  | Keyframe_match of Keyframe_match.t
      (** [core.keyframe_match@1]: one fit per reference, in order. *)
  | Camera_place of Camera_place.t
      (** [core.camera_place@1]: the camera in each map, in order. *)
  | Upright_quads of Upright_quads.t
      (** [core.upright_quads@1]: the quads found, the palest level first. *)
  | Ocr of Ocr.t  (** [core.ocr@1]: the line of text read. *)
  | Pixel_shifts of Pixel_shifts.t
      (** [core.pixel_shifts@1]: how far each part of the picture moved. *)
  | Other of json  (** a kind this side does not know yet, kept verbatim *)

type frame = Probe_result.frame = {
  seq : int;
  t_ms : float;
  probes : (string * probe_result) list;
}
(** One [frame] notification. [probes] keeps the daemon's order and holds only
    the results that changed since the previous frame (all of them on the first
    frame after a subscribe or a load); the session fills in the rest. *)

type batch_done = Command.batch_done = {
  batch_id : string;
  seq : int;
  t_ms : float;
}
(** A [batch_done] notification: the batch [batch_id] has run all its commands,
    as of frame [seq] at [t_ms] on the daemon clock. *)

type backend = Backend.backend = {
  kind : string;
  game_code : string;
  frame_rate : float;
  width : int;
  height : int;  (** the frame's size in pixels *)
  viewport : box;
      (** where the game picture sits in the frame, normalized to it; probe
          boxes are relative to this (the whole frame on mGBA) *)
  game_width : int;
  game_height : int;
      (** the picture's native size in game pixels ([game_size] on the wire,
          240x160 on the GBA); templates are in these *)
}
(** What the daemon drives, from [hello]: the backend, the game, the frame's
    size and where the game picture sits in it ({!Backend.backend}). *)

type hello_result = Backend.hello_result = {
  protocol : int;
  daemon : string;
  backend : backend;
  probe_kinds : string list;
  watch_notes : string list;
}
(** The daemon's answer to [hello]: the protocol version, its own name and
    version, what it drives, the probe kinds it runs and the newer watch notes
    it takes. *)

type submit_result = Command.submit_result = {
  batch_id : string;
  start_seq : int;
}
(** The answer to [submit]: the batch taken, and the frame it starts on. *)

type error = Jsonrpc.error = {
  code : int;
  message : string;
  data : json option;
}
(** A JSON-RPC error answer: its code, a message for a person, and the details
    some errors carry (a lease refusal's holder). *)

(** {1 Messages} *)

(** A request's method and its params: what a client asks the daemon to do
    ({!Jsonrpc_call.call}). *)
type call = Jsonrpc_call.call =
  | Hello of { protocol : int; client : string; run : Hello_run.t option }
  | Load_state of { path : string }
  | Reset
      (** (v1.19) Resets the machine as its power switch would ([backend.reset],
          mGBA only); answered like [Load_state]. *)
  | Save_state of { path : string }
      (** Saves the emulator's state to [path] (a dev-loop op: a checkpoint's
          end saved as the next one's start). *)
  | Save_frame of { path : string }
      (** Writes the current frame to [path] as a PNG (a failure frame). *)
  | Upload_template of { png : string }
      (** [png]: the PNG file's bytes (base64 on the wire). *)
  | Upload_point_map of { points : string; descriptors : string }
      (** (v1.33) A map of n 3D points: the bytes of n x 3 little-endian float32
          and of n x 128 SIFT descriptors. *)
  | Subscribe of probe_spec list
  | Unsubscribe of string list
      (** probe ids; the daemon stops measuring them *)
  | Submit of {
      batch_id : string;
      start_at_t_ms : float option;
      commands : command list;
    }
  | Cancel
  | Cancel_then of { batch_id : string; commands : command list }
      (** (v1.15) [cancel] with [then]: drops the queued commands with no
          release and starts this batch in their place, the buttons both hold
          staying held (the fork's command dispatched over a running one) *)
  | Status  (** the daemon's health; served to every client *)
  | Lease_acquire of { owner : string; ttl_ms : int option; take_over : bool }
      (** takes the input lease for this connection, or renews it; [ttl_ms]
          defaults to the daemon's (60 s); [take_over] (v1.28) takes it from
          another connection holding it (a person's Take Control over a tool),
          sent only when [true] *)
  | Lease_release
  | Shutdown
      (** (v1.23) every button released and the daemon ended: its holder's way
          to stop it on every platform *)
  | Keepawake_set of { seconds : int; key : string }
      (** (v1.26) the keep-awake in force from now: [key] after [seconds] with
          no input, 0 = off; its holder's, on a connection of its own *)
  | Viewport_set of { viewport : string }
      (** (v1.29) where the game picture sits from now on, a [--viewport] value,
          for the [hello]s and [subscribe]s that follow *)

type request = Jsonrpc.request = { id : int; call : call }
(** A call with the id its response will carry. *)

type response = Jsonrpc.response = { id : int; outcome : (json, error) result }
(** A response does not name its method (JSON-RPC pairs it with its request by
    [id]); decode [Ok] with the [*_result] decoder for that request's method. *)

type gap = Jsonrpc_notification.gap = {
  from_seq : int;
  to_seq : int;
  from_t_ms : float;
  to_t_ms : float;
}
(** A [gap] notification (v1.21): frame sequence numbers [from_seq..to_seq]
    (inclusive) were missed while an [every] probe was subscribed, between
    [from_t_ms] and [to_t_ms]. *)

(** A message no one answers, from the daemon or from the program. *)
type notification = Jsonrpc_notification.notification =
  | Frame of { load : int; frame : frame }
      (** [frame]: how many [backend.load_state] calls had succeeded when the
          daemon took the frame. Session bookkeeping, not a measurement, so it
          stays out of {!frame}. *)
  | Gap of gap
      (** [gap], from the daemon: skipped frames under [delivery: "every"]. *)
  | Batch_done of batch_done
  | Watch_plan of Watch.plan
      (** From the program: its checkpoint's events and their states, for the
          watch page. The daemon keeps it off the wire log. *)
  | Watch_log of string
      (** From the program: one story log line, for the watch page; off the wire
          log too. *)
  | Watch_run of Watch_run.t
      (** From the program: the chain of checkpoints it runs and the current
          one's trials, for the watch page; off the wire log too. *)
  | Watch_counters of Watch.counter list
      (** From the program: live key-value counters for the watch page (v1.21);
          off the wire log too. *)
  | Watch_boxes of Watch.boxes
      (** From the program: what it sees, as labelled boxes on the watch page
          (v1.35); off the wire log too. Only to a daemon whose {!hello_result}
          lists ["boxes"]: an older one answers with an error. *)
  | Stop of string
      (** From the daemon: someone pressed Stop on the watch page (the reason).
          The daemon has already cancelled the queued commands and released
          every button; the program ends at its next wait. *)
  | Keepawake of { key : string; idle_ms : int }
      (** In the wire log only (a [Daemon] line), never sent: the daemon pressed
          [key] to keep the console awake after [idle_ms] with no input
          (daemon/src/keep_awake.h). *)

(** Any JSON-RPC message: a request, its response, or a notification. *)
type message = Jsonrpc.message =
  | Request of request
  | Response of response
  | Notification of notification

val method_name : call -> string
(** The call's method on the wire, e.g. ["backend.load_state"]. *)

val message_of_json : json -> (message, string) result
(** One decoded message; an unknown method or a malformed envelope or params is
    an [Error]. *)

val json_of_message : message -> json
(** One message, as {!message_of_json} reads it. *)

val message_of_string : string -> (message, string) result
(** Parses one line; bad JSON is an [Error] too. *)

val string_of_message : message -> string
(** One line, no trailing newline. *)

(** {1 Results} *)

val hello_result_of_json : json -> (hello_result, string) result
(** The [hello] result. *)

val json_of_hello_result : hello_result -> json
(** The [hello] result, as {!hello_result_of_json} reads it. *)

type load_state_result = Backend.load_state_result = { seq : int; load : int }
(** The [seq] after loading and the daemon's new [load] count. *)

val load_state_result_of_json : json -> (load_state_result, string) result
(** The [backend.load_state] (or [backend.reset]) result. *)

val json_of_load_state_result : load_state_result -> json
(** The [backend.load_state] result, as {!load_state_result_of_json} reads it.
*)

val save_result_of_json : json -> (int, string) result
(** The [seq] of the frame a [backend.save_state] or [backend.save_frame] saved.
*)

val json_of_save_result : int -> json
(** [{"seq": n}], as {!save_result_of_json} reads it. *)

val upload_template_result_of_json : json -> (string, string) result
(** The template's hash: lowercase hex SHA-256 of the PNG bytes. *)

val json_of_upload_template_result : string -> json
(** The [probe.upload_template] result for this hash. *)

val upload_point_map_result_of_json : json -> (string, string) result
(** The map's hash: lowercase hex SHA-256 of its points' bytes followed by its
    descriptors'. *)

val json_of_upload_point_map_result : string -> json
(** The [probe.upload_point_map] result for this hash. *)

val subscribe_result_of_json : json -> (string list, string) result
(** The [subscribe] result: the ids of the probes now subscribed. *)

val json_of_subscribe_result : string list -> json
(** The [subscribe] result, [{"subscribed": [ids]}]. *)

val unsubscribe_result_of_json : json -> (string list, string) result
(** The ids that were subscribed and are now removed. *)

val json_of_unsubscribe_result : string list -> json
(** The [unsubscribe] result, [{"unsubscribed": [ids]}]. *)

val submit_result_of_json : json -> (submit_result, string) result
(** The [submit] result. *)

val json_of_submit_result : submit_result -> json
(** The [submit] result, as {!submit_result_of_json} reads it. *)

val cancel_result_of_json : json -> (int, string) result
(** The [cancel] result's [released_seq]: the frame on which every button was
    released. *)

val json_of_cancel_result : int -> json
(** The [cancel] result, [{"released_seq": n}]. *)

module Watch = Watch

module Watch_run = Watch_run
(** The watch page's plan and log notifications. *)

module Watch_registry = Watch_registry
(** The registry of live watch pages ([gamepilot runs]). *)

module Daemon_status = Daemon_status
(** The [status] result: decode it with [Daemon_status.of_json]. *)

module Lease = Lease
(** The input lease: [lease.acquire] and [lease.release] results, refusals. *)

module Shutdown = Shutdown
(** The [shutdown] method's result (v1.23). *)

module Keepawake = Keepawake
(** The [keepawake.set] method's result (v1.26). *)

module Hello_run = Hello_run
(** The run a [hello] names: its folder for the connection's records (v1.29). *)

module Viewport_setting = Viewport_setting
(** The [viewport.set] method's result (v1.29). *)

(** {1 Wire log} *)

(** Which way a logged message went ([dir] on the wire). *)
type direction = Wire_log.direction =
  | In  (** from the client *)
  | Out  (** to the client *)
  | Daemon
      (** the daemon's own act, sent to no one: its keep-awake press. Replay
          skips it. *)

type log_line = Wire_log.log_line = {
  dir : direction;
  t_ms : float;
  conn : int option;
  owner : string option;
  msg : message;
}
(** One line of the daemon's wire log: one message, which way it went, when
    (daemon clock), on which connection and, for input, under whose lease. *)

val log_line_of_json : json -> (log_line, string) result
(** One wire log line; a missing field or an unknown [dir] is an [Error]. *)

val json_of_log_line : log_line -> json
(** One wire log line, as {!log_line_of_json} reads it. *)

(** {1 Probing saved images} *)

type image_probes = string * (string * probe_result) list
(** One line of the daemon's offline [probe_images] tool
    ([{"image": path, "probes": {id: result}}]): the image's path as printed and
    its probe results by id, as in a {!frame}. *)

val image_probes_of_json : json -> (image_probes, string) result
(** One line of the tool's output. *)

val image_probes_of_string : string -> (image_probes list, string) result
(** The tool's whole output, one image per non-blank line, in order. *)

val read_image_probes : string -> (image_probes list, string) result
(** Reads the tool's output file at this path. *)
