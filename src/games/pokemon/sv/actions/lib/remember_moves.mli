(** A party member remembers moves from the summary (GamePilot's own: the fork
    has no move relearn). From the overworld: X, Left to the party, Down to the
    member, A, A on "Summary", Right to the moves page; then per move: A, A on
    "Remember" (the remember list, cursor on its top row), Down to the plan's
    row, A, Yes. With a free slot the game says the move is remembered and it
    goes last; with four moves it asks which to forget and shows the forget list
    (the four moves and the new one), Down to the plan's slot, A, Yes, and the
    new move takes that slot. B back to the overworld at the end, and after a
    failure.

    Each move is checked by its type icon ({!Sv_readers.Type_icon.shows}): the
    remember list's row before it is picked, its slot on the moves page after.
    The member is not checked (the main menu's cursor is checked on the lead
    before the Downs). The battles use the move slots in their plan's order
    ({!Sv_rules.Action.default_move_slots} when it names none: the top move,
    [forget_slot] 1, first), so the slot a move takes is the battle prep. *)

(** What the game shows after the Yes on "remember this move?". *)
type after_yes =
  | Learned of Wire.rgb option list
      (** The move took a free slot: back on the moves page, its four slots'
          icon colours. *)
  | Asks_to_forget
      (** Four moves known: the forget list, its cursor on slot 1. *)

type game_steps = {
  open_moves_page : member:int -> (Wire.rgb option list, string) result;
      (** From the overworld to the member's moves page: its four slots' type
          icon colours ([None]: empty). *)
  open_remember_list : unit -> (unit, string) result;
      (** From the moves page to the remember list, its cursor on row 0. *)
  point_at_row : row:int -> (Wire.rgb option, string) result;
      (** Down [row] times from the cursor's row: the type icon colour of the
          row it lands on. *)
  remember : unit -> (after_yes, string) result;
      (** A on the row, Yes, then A through the game's messages. *)
  point_at_slot : slot:int -> (Wire.rgb option, string) result;
      (** In the forget list, Down to move slot [slot] (1 to 4): its type icon
          colour. *)
  forget : unit -> (Wire.rgb option list, string) result;
      (** A on the slot, Yes, then A through the game's messages to the moves
          page: its four slots' icon colours. *)
  leave : unit -> unit;  (** B until the overworld. *)
  log : string -> unit;
}
(** What remembering moves reads and does in the game. *)

val run :
  game_steps ->
  member:int ->
  moves:Sv_rules.Remember_move.t list ->
  (unit, string) result
(** Remembers [moves] in order for party slot [member], then leaves. Fails,
    after leaving, on four moves and no [forget_slot], an icon not of the move's
    type, no row of the type in 40, or a failed step. A [forget_slot] named on a
    free slot goes unused. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** What {!live_game_steps} reads: {!Sv_readers.Overworld},
    {!Sv_readers.Menu_highlight}, {!Sv_readers.Summary_moves},
    {!Sv_readers.Move_list}, {!Sv_readers.Dialog_box} and {!Sv_readers.Yes_no}.
*)

val live_game_steps : log:(string -> unit) -> game_steps
(** The Switch's steps, under {!probes}: the fork's summary timings (A, 5 s,
    Right, 1 s, as its swap of the starter's moves in
    PokemonSV_AutoStoryTools.cpp), each screen waited for by its reader; A on a
    message box once its arrow shows, or once it has read as printing for 2.5 s
    (a dark capture can hide the arrow). *)
