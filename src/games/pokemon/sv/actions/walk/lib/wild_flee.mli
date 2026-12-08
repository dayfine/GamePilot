(** Fleeing a wild battle that interrupted a walk: Run from the battle menu
    until the overworld is back, backing out of the move menu and through dialog
    with B. A Run that brings the battle menu back 3 times is trapped, and the
    fight goes on with Tackle until the battle ends. Moved unchanged out of
    {!Walk_wild_battle}. *)

type screen = Story_walk.screen = { dialog : bool; overworld : bool }
(** The screen facts a flee needs. *)

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
      (** {!Sv_readers.Battle_menu.read}: the selected slot, 0 Fight .. 3 Run.
      *)
  read_move_slot : unit -> int option;
      (** {!Sv_readers.Battle_move_menu.read}: the selected move, 0..3. *)
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What a flee reads and does in the game. *)

val run_slot : int
(** The battle menu's Run row. *)

val step_wait_ms : int
(** The wait between looks when no button is due. *)

val off_menu :
  game_steps ->
  screen ->
  move:int option ->
  on_moves:Wire.button ->
  pressed_at:float ->
  float
(** One step off the battle menu, [move] the move menu's read: [on_moves] on the
    move menu, B through dialog and screens no reader knows for 5 s, else a
    wait. Returns when a button was last pressed ([pressed_at] when none was).
*)

val flee : game_steps -> (unit, Engine_run.Failure.cause) result
(** Runs until the overworld shows: [flee_failed] after 30 s,
    [trapped_fight_failed] when a trapped fight does not end in 90 s. *)
