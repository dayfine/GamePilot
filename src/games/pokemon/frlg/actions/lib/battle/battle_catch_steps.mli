(** FireRed/LeafGreen battle adapter for {!Pokemon_catch.Catch_runner}, over
    {!Pokemon_battle.Battle.game_steps} and {!Frlg_readers.Battle_hud}.
    GamePilot's own module (not in the fork).

    It never runs from a battle, answers YES to "Use next POKéMON?" so it never
    flees after a faint, and pauses on a level-up, move to learn, evolution or
    timeout. A ball counts as a catch only on the nickname question
    ({!Battle_catch_end}). Its policies are {!Catch_policies}. *)

type bag_layout = {
  ball_row : int;
      (** 0-based row of the target Poké Ball from the top of the Poké Balls
          pocket. *)
  heal_row : int option;
      (** 0-based row of the healing item in the Items pocket; [None]: no heal
          is configured, and a heal fails with nothing pressed rather than use
          the pocket's first row. *)
}
(** Bag row offsets used when throwing a ball or healing in battle. *)

type config = {
  initial_active_slot : int;
      (** 1-based party slot sent out at the start of the battle. *)
  bag : bag_layout;  (** Bag pocket row offsets. *)
  event_timeout_ms : int;
      (** Maximum time in ms to wait for the next FRLG battle event. *)
}
(** Configuration for {!make}. *)

val default_event_timeout_ms : int
(** Default timeout in ms when waiting for the next battle event (30000 ms). *)

val default_config : config
(** Default party slot, bag rows, and battle event timeout. *)

val make :
  ?battle:Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
  ?catch_end:(balls_thrown:int -> Pokemon_catch.Catch_runner.event) ->
  ?log:(string -> unit) ->
  config ->
  Pokemon_catch.Catch_runner.game_steps
(** Build FRLG {!Pokemon_catch.Catch_runner.game_steps}. Defaults [battle] to
    {!Frlg_battle.Battle_steps.make}. After a ball, the battle's end or a Yes/No
    goes to [catch_end] (default {!Battle_catch_end.on_console}), which says
    whether it was a catch: never the battle's end alone. *)
