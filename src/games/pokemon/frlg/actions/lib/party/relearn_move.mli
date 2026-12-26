(** Teaches a party member a move of its own learnset again, at Two Island's
    Move Maniac, in place of a named move (pokefirered
    data/maps/TwoIsland_House/scripts.inc and src/learn_move.c). GamePilot's
    own: the fork has no such step. *)

type request = {
  slot : int;  (** the member's party slot, from 1 *)
  move : string;  (** the move's slug, ["sleep-powder"] *)
  forget : string;  (** the known move it replaces *)
}
(** The move to teach again, to whom, and what it takes the place of. *)

(** What the list's arrow points at. *)
type list_line =
  | Move of string  (** a move's slug *)
  | Cancel  (** the last line *)
  | Unread  (** no move name reads there *)

type game_steps = {
  known_moves : unit -> string list option;
      (** the member's moves off its summary, from the overworld and back;
          [None] when they do not read *)
  open_list : unit -> unit;
      (** talks to him, YES, the member, up to his list of moves *)
  line_at_arrow : unit -> list_line;
  arrow_down : unit -> unit;
  choose_line : unit -> unit;
      (** the arrow's move, YES to every question, up to the list of known moves
          to forget one from *)
  forget_row : int -> unit;
      (** forgets this row (from 0), then back to the overworld *)
}
(** What the action reads and does in the game. *)

val max_lines : int
(** Lines looked at before giving up: 25, above the 20 moves pret's list can
    hold and CANCEL. *)

val relearn :
  game_steps ->
  log:(string -> unit) ->
  request ->
  (unit, Pokemon_engine.Failure.cause) result
(** Does nothing when the member knows the move. Before the talk: [no_summary]
    or [relearn_refused] ([forget] not known, a free move slot). In his list:
    [not_in_list], [list_unread]. After it: [no_summary], or [not_relearned]
    unless the member knows the move and not [forget]. *)
