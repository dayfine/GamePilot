(** A shiny Tyrogue made a Hitmontop: at Lv 20 it evolves into one only with
    Attack equal to Defense (pret pokefirered src/pokemon.c,
    [EVO_LEVEL_ATK_EQ_DEF]). Rare Candies take it to Lv 19, its stats read at
    each level narrow its IVs, {!Equal_stats_vitamins} works out the Protein or
    Iron, and the last candy is given only once those are in. Every failure
    before it leaves a Tyrogue, and nothing is saved here. GamePilot's own. *)

type reading = {
  species : string option;  (** The species shown; [None] when unread. *)
  shiny : bool;  (** The shiny star shows. *)
  observation : Frlg_rng.Rng_miss_search.observation;
      (** Its level, nature and stats. *)
}
(** One look at a member's summary. *)

type game_steps = {
  read_summary :
    slot:int -> (reading option, Pokemon_engine.Failure.cause) result;
      (** From the overworld and back: the member's summary; [None] when its
          level did not read. *)
  count_item : string -> (int option, Pokemon_engine.Failure.cause) result;
      (** From the overworld and back: the item's count in the bag; [None] when
          it did not read. *)
  use_candy :
    slot:int -> evolve:bool -> (unit, Pokemon_engine.Failure.cause) result;
      (** From the overworld and back: one Rare Candy, new moves declined, an
          evolution let through or cancelled. *)
  use_vitamin :
    slot:int -> string -> (unit, Pokemon_engine.Failure.cause) result;
      (** From the overworld and back: one ["protein"] or ["iron"]. *)
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

val tyrogue : string
(** ["tyrogue"]. *)

val hitmontop : string
(** ["hitmontop"]. *)

val run :
  game_steps ->
  base:Frlg_rng.Base_stats.stats ->
  slot:int ->
  (unit, Pokemon_engine.Failure.cause) result
(** The Tyrogue in [slot] (base stats [base]) made a Hitmontop, read on its
    summary. Fails before the evolution, with a cause saying what to do, when a
    reading, the bag or the IVs do not promise a Hitmontop. *)
