(** A plan's [talk_refusing_choice]: a talk cleared to the overworld that fails
    if it offers a choice, as talking again to Glaseado Gym's Snow Slope Run
    staff offers the run after a lost one. Where it differs: the fork's
    clear_dialog (Programs/PokemonSV_WorldNavigation.cpp) presses A through the
    post-run talk and finds a lost run only at the receptionist
    (PokemonSV_AutoStory_Segment_30.cpp, checkpoint_76). *)

type screen = {
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  choice : bool;
      (** {!Sv_readers.Yes_no.read} other than [Not_shown], or a talk's menu
          with its cursor on the top row
          ({!Sv_readers.Mart_screens.clerk_on_buy}). *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
}
(** What the talk reads on a frame. *)

type game_steps = {
  read_screen : unit -> screen;  (** The screen on a fresh frame. *)
  press_a : unit -> unit;  (** One press of A and its wait. *)
  press_b : unit -> unit;  (** One press of B and its wait. *)
  wait : int -> unit;  (** Nothing pressed for that many ms. *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
}
(** What the talk reads and does in the game. *)

(** How the talk ended without a choice. *)
type outcome =
  | Talked  (** A talk showed and ended at the overworld. *)
  | No_talk
      (** A pressed at the overworld and no box within {!no_talk_ms}: nothing
          was asked. *)

val poll_ms : int
(** 250: the wait between two reads while no button is pressed. *)

val no_talk_ms : int
(** 3000: how long the overworld may stay after the A that starts the talk
    before the talk counts as {!No_talk}. *)

val run :
  game_steps ->
  wait_for_talk:bool ->
  limit_ms:int ->
  (outcome, Engine_run.Failure.cause) result
(** A once at the overworld to start the talk (none with [wait_for_talk]), A on
    each line with its arrow, until the overworld after it. A choice is backed
    out of with B and fails with ["choice_refused"]; ["overworld_failed"] after
    [limit_ms]. *)
