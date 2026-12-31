(** What every live Trade Center step shares: presses with the gaps a console
    takes, and a poll over new frames until a step is done. GamePilot's own,
    timed on the lab's consoles. *)

type config = {
  hold_ms : int;  (** How long each button is held. *)
  walk_gap_ms : int;  (** The gap after a D-pad tap that walks a tile. *)
  menu_gap_ms : int;  (** The gap after a press on a menu or the grid. *)
  text_gap_ms : int;  (** The gap after a press on a text box. *)
  desk_timeout_ms : int;  (** From the attendant's talk to the Trade Center. *)
  seat_timeout_ms : int;  (** From the chair to the trade screen. *)
  sit_timeout_ms : int;  (** From the last tap to the chair's "Please wait". *)
  sit_tries : int;  (** How often a missed chair is tried again. *)
  screen_timeout_ms : int;  (** For one menu or prompt to show. *)
  trade_timeout_ms : int;  (** For a trade and its evolutions. *)
  door_timeout_ms : int;  (** From the last tap to the leave question. *)
  door_tries : int;  (** How often a missed door is tried again. *)
  leave_timeout_ms : int;  (** From the chair back to the 2F. *)
  poll_ms : int;  (** How long one wait for a new frame lasts. *)
  max_cursor_steps : int;  (** D-pad presses to bring the grid's cursor in. *)
}
(** Timings and limits of the live steps. *)

val default_config : config
(** The console's timings: presses at least 600 ms apart. *)

val walk : config -> Wire.button -> unit
(** One D-pad tap, then {!field-walk_gap_ms}. *)

val menu : config -> Wire.button -> unit
(** One press on a menu, then {!field-menu_gap_ms}. *)

val text : config -> Wire.button -> unit
(** One press on a text box, then {!field-text_gap_ms}. *)

(** What one frame tells a polling step. *)
type 'a step =
  | Done of 'a  (** Finished, with its result. *)
  | Continue  (** Look at the next frame. *)
  | Fail of string  (** Give up, saying why. *)

val poll :
  config ->
  timeout_ms:int ->
  label:string ->
  (Effects.measurements -> 'a step) ->
  ('a, string) result
(** Calls the step on each new frame until it is [Done] or [Fail], or the time
    runs out ([Error "<label>: timed out"]); renews the console lease
    periodically while polling and when a frame wait times out. *)

val probes : Wire.probe_spec list
(** The Trade Center's, the Direct Corner's and the 2F column's probes. *)
