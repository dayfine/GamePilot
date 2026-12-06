(** A wild battle that interrupted an overworld walk or ride: fought by default
    (our lead outlevels the early wilds, so one attack usually wins), fled when
    the fight drags on ({!Sv_actions.Walk_wild_battle_choice}: the run's [wild]
    option, [flee] to run at once).

    A fight moves the battle menu's cursor to Fight (slot 0) and presses A,
    presses A on the move menu (the selected move), B on dialog (B advances the
    text and answers No to "learn a new move?" or an evolution; never A once the
    battle has started), and otherwise waits 400 ms. Each time the battle menu
    comes back is a turn; on the 4th (3 turns not won) or after 90 s, it flees:
    B off the move menu, Run (slot 3) and A, B on dialog, until the overworld
    (30 s at most). Fleeing at once presses A on dialog instead, as the walks
    always fled. A flee whose Run brings the menu back 3 times is trapped and
    fights on with move 2 (Tackle) until the battle ends (90 s at most). *)

type screen = Story_walk.screen = { dialog : bool; overworld : bool }
(** The screen facts needed to tell a wild battle from overworld dialog. *)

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
(** What {!check_interrupt} reads and does in the game. *)

val check_interrupt :
  game_steps ->
  choice:Sv_actions.Walk_wild_battle_choice.t ->
  ride:bool ->
  expect_talk:bool ->
  unit ->
  (Map_walk.interrupt, Engine_run.Failure.cause) result
(** Called when a walk or ride leaves the overworld: waits for a wild-battle
    menu, then fights it or flees, as [choice] says, and returns [Battle_over]
    back in the overworld; or reports that expected dialog started. A dialog
    with no battle menu by the battle deadline is a Rotom Phone call: B until
    the overworld is back, then [Battle_over] ([call_not_over] after 60 s). A
    dialog over the overworld when no talk is expected (an evolution after a
    win) is gone through with B ({!After_wild_win.clear_dialog}), then
    [Battle_over]. [flee_failed] when a flee does not reach the overworld in 30
    s; [trapped_fight_failed] when a trapped fight does not in 90 s. *)

val clear :
  game_steps ->
  choice:Sv_actions.Walk_wild_battle_choice.t ->
  (unit, Engine_run.Failure.cause) result
(** After a failed end save: presses B (closing the ball wheel the save's X
    opens in a battle), watches 2 s for a wild battle's menu and fights or flees
    it back to the overworld, as [choice] says. [no_wild_battle] when no battle
    menu shows, so the save's own failure stands. *)
