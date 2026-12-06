(** A battle against a Titan, as the fork's Titan checkpoints play it (Segment
    14's Bombirdier, PokemonSV_AutoStory_Segment_14.cpp; Klawf, Great Tusk or
    Iron Treads, Orthworm and Dondozo in Segments 19, 18, 24 and 27): the fork's
    check of the Titan's HP bar (PokemonSV_AutoStoryTools.cpp), then each phase
    by the fork's wild battle that presses A (PokemonSV_WorldNavigation.cpp),
    stopping at a dialog box or at the overworld, and between two phases of one
    battle the fork's dialog clearing, stopping at the battle menu: A on each
    dialog box until the battle menu is back. A Titan is never fled.

    Where it differs:
    - The fork checks the Titan's green HP bar (box (0.3948, 0.0890, 0.2208,
      0.0210), 10 tries 2 s apart) before a battle's first phase; no reader of
      it exists yet (no Titan frame recorded), so {!live_game_steps} logs that
      it is not checked. The check is {!game_steps}' [confirm_titan], where the
      reader goes once a console run records the frames.
    - The fork presses A on the action menu and mashes A on the move menu (the
      top move, the next after 3 refusals); this plays the trainer battle's
      script ({!Trainer_battle.script}: the plan's move slots, default 0, 2, 3,
      1, the next on a refusal, members 1 to 5 sent in after a faint), and
      answers "Use next Pokemon?" Yes. The fork fails when its lead faints.
    - The fork's phase after the talk also presses A on the battle's own text
      arrow; the battle steps press B on text, as in a trainer battle. *)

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
(** [confirm_titan], then [phases] phases (at least 1), each but the last to a
    dialog box and then [resume_after_talk], the last to [ends]; the phases in
    [double_phases] (default none) as double battles. Bombirdier's second phase
    on console A (02.24, 2026-12-06, Scarlet) put a partner beside the lead, and
    its target screen read as a refused move on every slot. The first error
    stops the battle. *)

val clear_talk_wait_ms : int
(** 30 s: the wait of the fork's dialog clearing for its next dialog box or the
    battle menu. *)

val live_game_steps :
  moves:int list -> picture:Wire.box -> log:(string -> unit) -> game_steps
(** The Switch's steps: each phase {!Pokemon_battle.Scripted_battle} on
    {!Battle_steps} ([wild], and [end_on_dialog] as asked) with its probes; the
    talk between phases read with {!Sv_readers.Dialog_box} and
    {!Sv_readers.Battle_menu}: A (160 ms held, 840 ms after) on a dialog box
    with its arrow, A blind after 25 s with none, failing after
    {!clear_talk_wait_ms} with nothing seen or 5 min in all. [moves] are the
    move slots each phase tries in order. *)
