(** Titan battle, ported from PokemonSV_AutoStory_Segment_14.cpp,
    PokemonSV_AutoStoryTools.cpp and PokemonSV_WorldNavigation.cpp: confirm the
    Titan, play each phase without fleeing, and clear dialog between phases.

    Where it differs: no Titan HP-bar reader yet ([confirm_titan] logs and
    passes); phases use {!Trainer_battle.script} and send in bench members on
    faint rather than failing; battle text presses B instead of A. *)

type game_steps = {
  confirm_titan : unit -> (unit, string) result;
      (** The Titan's HP bar shows: the battle is the Titan's. *)
  play_phase : end_on_dialog:bool -> double:bool -> (unit, string) result;
      (** One phase, to a dialog box with no battle screen when [end_on_dialog],
          else until the battle leaves the screen; [double] when a partner
          fights beside the lead, so each move is confirmed on the target
          screen. *)
  resume_after_talk : unit -> (unit, string) result;
      (** A on each dialog box until the battle menu is back. *)
  log : string -> unit;
}
(** What a Titan battle reads and does in the game. *)

val run :
  ?double_phases:int list ->
  game_steps ->
  phases:int ->
  ends:Sv_rules.Action.titan_end ->
  (unit, string) result
(** Run [confirm_titan] then [phases] (>= 1) phases, each but the last ending at
    a dialog and [resume_after_talk], the last at [ends]. Phases in
    [double_phases] (default none) run as double battles; stops on first error.
*)

val clear_talk_wait_ms : int
(** 30 s: the wait of the fork's dialog clearing for its next dialog box or the
    battle menu. *)

val live_game_steps :
  moves:int list -> picture:Wire.box -> log:(string -> unit) -> game_steps
(** Live Switch steps: runs each phase via {!Pokemon_battle.Scripted_battle} on
    {!Battle_steps} trying [moves] in order, and clears between-phase dialog up
    to {!clear_talk_wait_ms} per box. *)
