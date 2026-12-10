(** A wild battle that interrupted an overworld walk or ride is fought with the
    walk's move: our lead outlevels the early wilds. After 3 turns not won (a
    turn is a move taken, never a refused press or B out of an unread move
    menu), 90 s, or every move refused ({!Move_menu_watch}), it flees; a flee
    that cannot run fights on with Tackle. A battle screen no reader knows for 5
    s gets B, unless it is the prompt a fainted lead brings up: then Run is
    chosen on it ({!Wild_flee.flee_fainted}). A Rotom Phone call that interrupts
    a ride is gone through with B, once no late evolution or move Yes/No shows
    ({!After_wild_win}). *)

type screen = Story_walk.screen = { dialog : bool; overworld : bool }
(** The screen facts needed to tell a wild battle from overworld dialog. *)

type game_steps = {
  read_screen : unit -> screen;
  read_grey_box : unit -> bool;
      (** {!Sv_readers.Dialog_box.grey_box}: a person's light grey box shows.
          Off the overworld, only it is the expected talk. *)
  read_battle_slot : unit -> int option;
      (** {!Sv_readers.Battle_menu.read}: the selected slot, 0 Fight .. 3 Run.
      *)
  read_move_slot : unit -> int option;
      (** {!Sv_readers.Battle_move_menu.read}: the selected move, 0..3. *)
  read_next_pokemon_prompt : unit -> int option;
      (** {!Sv_readers.Next_pokemon_prompt.read} on a fresh frame: the faint
          prompt's lit row, 0 the next Pokémon, 1 Run. *)
  level_up : Pokemon_battle.Level_up.game_steps;
      (** What comes after a win ({!After_wild_win}): evolutions and moves. *)
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What {!check_interrupt} reads and does in the game. *)

val check_interrupt :
  game_steps ->
  wild_move:int option ->
  ride:bool ->
  expect_talk:bool ->
  unit ->
  (Map_walk.interrupt, Engine_run.Failure.cause) result
(** When a walk or ride leaves the overworld: a wild battle ended
    ([Battle_over]), the expected dialog ([Talk_started], {!Talk_confirm.held}
    if over the overworld), or a dialog over the overworld with no talk expected
    gone through ({!After_wild_win.clear_dialog}); [Error] past the time. *)

val clear : game_steps -> (unit, Engine_run.Failure.cause) result
(** After a failed end save: presses B (closing the ball wheel the save's X
    opens in a battle) and ends a wild battle whose menu shows within 2 s.
    [no_wild_battle] when none shows, so the save's own failure stands. *)

val retry_over_battle :
  game_steps ->
  wild_move:int option ->
  battles:int ->
  (unit -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** [f], tried again after each failure over a wild battle that is then ended
    ({!check_interrupt}), at most [battles] times; else [f]'s failure. *)
