(** Fleeing a wild battle that interrupted an overworld walk or ride. *)

type screen = Story_walk.screen = { dialog : bool; overworld : bool }
(** The screen facts needed to tell a wild battle from overworld dialog. *)

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What {!check_interrupt} reads and does in the game. *)

val check_interrupt :
  game_steps ->
  ride:bool ->
  expect_talk:bool ->
  unit ->
  (Map_walk.interrupt, Engine_run.Failure.cause) result
(** Called when a walk or ride leaves the overworld: waits for a wild-battle
    menu, flees back to the overworld, or reports that expected dialog started.
*)

val retry :
  game_steps ->
  flees_left:int ->
  after_flee:(unit -> (unit, Engine_run.Failure.cause) result) ->
  (unit -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** [f ()]; when it fails off the overworld and a wild battle is fled
    ({!check_interrupt}), [after_flee ()] (a ride mounted again) and [f] again,
    at most [flees_left] times; else [f]'s failure. *)
