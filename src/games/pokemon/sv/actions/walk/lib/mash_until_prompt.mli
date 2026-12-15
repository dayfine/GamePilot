(** A plan's [mash_until_prompt]: A on each finished dialog line until a choice
    prompt shows (Programs/PokemonSV_WorldNavigation.cpp), and optionally
    answers a sequence of prompts (PokemonSV_AutoStory_Segment_33.cpp).

    Where it differs: GamePilot has no choice-arrow reader, so a prompt is a
    {!Sv_readers.Dialog_box} without its advance arrow for [settle_ms]. A is
    pressed only when the arrow shows, so the mash never picks a choice early.
*)

(** Which way a choice box's cursor moves. *)
type cursor_dir =
  | Up  (** D-pad up, for a negative answer offset. *)
  | Down  (** D-pad down, for a positive answer offset. *)

type game_steps = {
  read_dialog : unit -> Sv_readers.Dialog_box.t;
      (** The dialog box on a fresh frame. *)
  press_a : unit -> unit;  (** One press of A and its wait. *)
  press_cursor : cursor_dir -> count:int -> wait_ms:int -> unit;
      (** Press [Up] or [Down] [count] times with [wait_ms] after each. *)
  mash_a : duration_ms:int -> wait_ms:int -> unit;
      (** Mash A for [duration_ms], then wait [wait_ms]. *)
  wait : int -> unit;  (** Nothing pressed for that many ms. *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
}
(** What the mash reads and does in the game. *)

val poll_ms : int
(** 250: the wait between two reads while no A is pressed. *)

val run :
  ?answers:int list ->
  game_steps ->
  settle_ms:int ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** A on each finished line until a prompt stays arrowless for [settle_ms]; with
    non-empty [answers], repeats per offset moving Down (positive) or Up
    (negative) then mashing A. Fails with ["prompt_failed"] after [limit_ms]. *)

val run_in_checkpoint :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  answers:int list ->
  settle_ms:int ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** {!run} with a checkpoint's steps, logging completion as ["SV <name>: ..."].
*)
