(** A checkpoint's postconditions ({!Postconditions.t}) checked against what the
    game read once its events were done. Ported from the fork's
    [check_postconditions()] and [postcondition_log_lines()]
    ([Pokemon/AutoStory/Pokemon_StoryPostconditionCheck.{h,cpp}], [frlg/lean]):
    one result per postcondition, passed, failed or not checked, with what was
    expected and read; a postcondition the game cannot read is not checked,
    never passed. The game-agnostic half (verdicts, counts, money, the log) is
    {!Engine_postcondition.Postcondition}; this module keeps the Pokémon
    promises and the plan's types.

    Where it differs: money is promised as a range or as what the checkpoint
    spent from the money read at its start ({!Engine_postcondition.Money}), and
    coins and items as a count, a floor or what the checkpoint gained from the
    count read at its start ({!Engine_postcondition.Count}), so the promise
    holds on any save, not only on the one the plan was made on; and the
    position stays the runner's end check (the runner's [end_at]), as before;
    party, coins and money are checked too ({!Postconditions.t} says why); and
    the runner fails a run on a postcondition not checked as well as a failed
    one (the C++'s [all_passed()]), so a promise nobody read never passes. *)

type start = {
  start_money : int option;
      (** The money read at the checkpoint's start, for a
          {!Engine_postcondition.Money.Spent} promise; [None] when not read. *)
  start_coins : int option;
      (** The coins read at the checkpoint's start, for a
          {!Engine_postcondition.Count.Gained} promise; [None] when not read. *)
  start_caught : int option;
      (** The species caught at the checkpoint's start, for a
          {!Engine_postcondition.Count.Gained} promise; [None] when not read. *)
  start_items : (string * int) list;
      (** Each item read at the checkpoint's start, for a
          {!Engine_postcondition.Count.Gained} promise, and its count; one left
          out was not read. *)
}
(** What a promise of a change is checked against: the counts read before the
    checkpoint's first event. *)

val nothing_at_start : start
(** Nothing read at the start. *)

type observed = {
  party : string option list option;
      (** Each member's species slug, slot 1 first; [None] for a member whose
          species did not read. [None] when the party was not read. *)
  items : (string * int) list;
      (** Each item read and its count in the bag (0: read, not there). An item
          left out was not read. *)
  coins : int option;
  caught : int option;  (** Species caught, off the Trainer Card. *)
  money : int option;
  start : start;
      (** What was read at the checkpoint's start, for a promise of a change. *)
  flags : (string * bool) list;
      (** Each flag read and whether it is set; one left out was not read. *)
  knows : (string * string list) list;
      (** Each member whose moves were read, by its species, and the moves, slot
          1 first: a species the party holds twice has an entry for each member
          read; one left out was not read. *)
  levels : (string * int) list;
      (** Each member whose level was read, by its species, and the level, as
          [knows]; one left out was not read. *)
  marks : string list option;
      (** Each party slot's held-item mark as read, slot 1 first; [None] when
          not read. *)
}

val nothing_read : observed
(** Nothing read. *)

(** {!Engine_postcondition.Postcondition.verdict}. *)
type verdict = Engine_postcondition.Postcondition.verdict =
  | Passed
  | Failed
  | Not_checked

type result = Engine_postcondition.Postcondition.result = {
  what : string;
  verdict : verdict;
  detail : string;
  change : Engine_postcondition.Postcondition.change option;
}
(** One result per postcondition ({!Engine_postcondition.Postcondition.result}).
*)

val check : Postconditions.t -> observed -> result list
(** The party, then each item, the coins, the caught count, the money, each
    flag, each member's moves, each member's level and the party's marks, in
    that order; a postcondition the plan leaves out gives no result. A promise
    of moves or a level passes when any member of the species read keeps it
    (each member's read shown, separated by [" / "]). *)

val unmet : result list -> result list
(** {!Engine_postcondition.Postcondition.unmet}. *)

val result_to_string : result -> string
(** {!Engine_postcondition.Postcondition.result_to_string}. *)

val log_lines : string -> result list -> string list
(** {!Engine_postcondition.Postcondition.log_lines} tagged ["Postcondition"]:
    {v
    [Postcondition] 01-celadon-setup coins: failed: expected 20, read 200
    v} *)
