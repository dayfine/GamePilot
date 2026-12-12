(** The pre-flight of a save: before the first checkpoint of a run on the
    console, does the loaded save hold what that checkpoint's plan needs? It
    joins into one table the needs {!Plan_needs} and {!Plan_preconditions}
    collect, what {!Need_reads} reads, and {!Need_check}'s verdict on each.

    GamePilot's own: the fork checks the save's place on the save card and its
    StoryPreflight only the program's settings. *)

type need = Need.t
(** {!Need.t}: one thing the save must hold. *)

val needs :
  ?options:Run_options.t ->
  Frlg_actions.Mart_plan.stocks ->
  before:Pokemon_engine.Postconditions.t option ->
  Pokemon_engine.Plan.t ->
  (need list, string) result
(** What the save must hold for the plan's first event, in the table's order:
    the declared preconditions, then the party, the money, the items, the place.
    [Error] for declared preconditions or plan args that do not decode. *)

val catchers : Pokemon_engine.Plan.t list -> (need list, string) result
(** {!Catcher_needs.of_plans}: the catchers the plans' [roamer_catch] events
    need, which the pre-flight of a run checks before its first checkpoint. *)

type read = Need_check.read = {
  observed : Pokemon_engine.Postcondition_check.observed;
  place : Frlg_readers.Start_frame.difference option;
      (** The frame after the load against the one kept at the start; [None]
          when none was kept or the frame did not read. *)
  members : Room_policy.member list option;
      (** Each member's species, level and moves on its summary
          ({!Frlg_actions.Party_summary}): the field moves and the room are
          judged on them. [None] when not read. *)
  card : Frlg_readers.Trainer_card_front.t option;
      (** The badges and stars on the Trainer Card
          ({!Frlg_actions.Trainer_card_badges}); [None] when not read. *)
}

(** {!Need_check.verdict}. *)
type verdict = Need_check.verdict = Ok | Mismatch | Not_read

type row = Need_check.row = { need : string; read : string; verdict : verdict }
(** {!Need_check.row}. *)

val describe : need -> string
(** {!Need.describe}: the need as the table's NEED column says it. *)

val asks_something : need -> bool
(** {!Need.asks_something}. *)

val compare : need list -> read -> row list
(** Each need judged on the read ({!Need_check.row}), in order. *)

val room : Party_room.need -> read -> row
(** The chain's free party slots ({!Party_room}) against the party read:
    [Mismatch] naming the members to deposit, or why too few may go (moves are
    not read here, so every member not named by the plans stays). Depositing is
    the developer's, at a PC: the runner has no [--make-room] yet. *)

val passed : row list -> bool
(** Every row [Ok]: a need not read fails the pre-flight too. *)

val table : row list -> string
(** A text table: NEED, READ, OK / MISMATCH / NOT READ, one row a line. *)

val reads_card : need list -> bool
(** {!Need_reads.reads_card}. *)

val to_read : need list -> Pokemon_engine.Postconditions.t
(** {!Need_reads.to_read}. *)
