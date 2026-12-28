(** A wild battle that interrupted an overworld walk or ride is met as the
    walk's [wild] says ({!Wild_battle_policy}): run from, or fought with the
    walk's move. A fight flees after 3 turns not won (moves taken, never a
    refused press), 90 s, or every move refused ({!Move_menu_watch}); a flee
    that cannot run fights on with Tackle; a fainted lead's prompt gets Run
    (then {!Lead_auto_heal.after_flee}), other unknown screens B after 5 s; a
    blackout fails at once ({!Wild_flee.blacked_out}). A ride's Rotom Phone call
    gets B once no evolution or move Yes/No shows. *)

type screen = Wild_flee.screen = {
  dialog : bool;
  overworld : bool;
  grey_box : bool;
}
(** The screen facts needed to tell a wild battle from overworld dialog, and a
    blackout from the battle. *)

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
  auto_heal : Lead_auto_heal.game_steps;
      (** The lead healed after a battle it fainted in, on a walk that fights.
      *)
  last_flee : unit -> float option;
  record_flee : float -> unit;
      (** {!Wild_battle_policy.game_steps}' two: the checkpoint run's last flee,
          read and kept. *)
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What {!check_interrupt} reads and does in the game. *)

val check_interrupt :
  game_steps ->
  wild:Sv_rules.Walk_args.wild ->
  ride:bool ->
  expect_talk:bool ->
  unit ->
  (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result
(** When a walk or ride leaves the overworld: a wild battle, met as [wild] says
    ({!Wild_battle_policy.meet}), ended ([Battle_over]); the expected dialog
    ([Talk_started], {!Talk_confirm.held} if over the overworld); other dialog
    gone through; [Error] past the time. *)

val clear : game_steps -> (unit, Engine_run.Failure.cause) result
(** After a failed end save: presses B (closing the ball wheel the save's X
    opens in a battle) and ends a wild battle whose menu shows within 2 s.
    [no_wild_battle] when none shows, so the save's own failure stands. *)

val retry_over_battle :
  game_steps ->
  wild:Sv_rules.Walk_args.wild ->
  battles:int ->
  (unit -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** [f], tried again after each failure over a wild battle that is then ended
    ({!check_interrupt}, met as [wild] says), at most [battles] times; else
    [f]'s failure. *)
