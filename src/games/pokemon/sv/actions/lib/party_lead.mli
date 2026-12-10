(** Puts a party member in slot 1, the lead a battle opens with, finding it by
    its moves (GamePilot's own: the fork's AutoStory never reorders the party).
    The member is told by the type icons on its summary's moves page
    ({!Sv_readers.Summary_moves}, {!Sv_readers.Type_icon.shows}), as
    {!Remember_moves} checks its moves: no text, any language. It is swapped
    with the lead through the party's "Move". *)

type game_steps = {
  read_moves : member:int -> (Wire.rgb option list, string) result;
      (** From the overworld to party slot [member]'s (1 to 6) moves page and
          back to the overworld: its four slots' type icon colours ([None]:
          empty). *)
  swap_with_lead : member:int -> (unit, string) result;
      (** From the overworld, the swap above for party slot [member] (2 to 6),
          then back to the overworld. *)
  log : string -> unit;
}
(** What putting a member in the lead reads and does in the game. *)

val run : game_steps -> moves:Sv_rules.Move_type.t list -> (unit, string) result
(** Puts the party member whose moves page shows [moves] (top first) in slot 1
    and checks slot 1 shows them after; fails when no slot shows them or a step
    fails. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** What {!live_game_steps} reads: {!Remember_moves.probes}' screens (the
    overworld, the main menu's highlight, the moves page, the dialog box). *)

val live_game_steps : log:(string -> unit) -> game_steps
(** The Switch's steps, under {!probes}: the moves pages as
    {!Remember_moves.live_game_steps} opens them, the swap's presses and its
    screens each waited for by their readers. *)
