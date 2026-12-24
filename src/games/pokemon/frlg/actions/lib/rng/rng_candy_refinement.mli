(** A Switch miss whose reading matches several states, narrowed with Rare
    Candies: each levels the caught Pokémon, whose new stats rule states out.
    Port of [refine_calibration_with_rare_candy]
    (PokemonFRLG_RngLoopRoutines.cpp) and [use_rare_candy] via {!Rare_candy}:
    {!refine} is the candy loop alone, shared by every miss that may spend
    candies (static, gift, wild, the egg's pond seed check); {!calibrate} adds
    the calibration decision. Differs: stats from the Summary; hits narrowed,
    not searched afresh; no candy when no level splits them (see the .ml). *)

module MS := Frlg_rng.Rng_miss_search

type game_steps = {
  use_rare_candy : slot:int -> bool;
      (** From the overworld: one Rare Candy on [slot] (from 1), declining moves
          and evolution, back to the overworld; [false] when it failed. *)
  read_miss : slot:int -> Rng_miss_calibration.summary_miss option;
      (** From the overworld: [slot]'s Summary read again, back to the
          overworld. *)
}
(** What the refinement does in the game. *)

val live_game_steps : log:(string -> unit) -> species:string -> game_steps
(** {!Rare_candy.run} with {!Pokemon_battle.Level_up_policy.decline_all}, and
    {!Summary_shiny_check.check_summary}. *)

type candies = {
  max_rare_candies : int;  (** At most this many on one miss. *)
  steps : game_steps;
  slot : int;  (** The caught Pokémon's party slot, from 1. *)
}
(** The Rare Candies one miss may use. *)

val live :
  log:(string -> unit) ->
  species:string ->
  max_rare_candies:int ->
  slot:int ->
  candies option
(** {!live_game_steps}' candies; [None] for 0. *)

(** Why {!refine} stopped. *)
type stop =
  | Determined
      (** The hits are one state, or [determined] holds: no candy is needed. *)
  | Out_of_candies  (** [max_rare_candies] used (none when 0). *)
  | Candy_failed  (** A Rare Candy failed: the hits before it. *)
  | Summary_unread
      (** The Summary after a candy did not read: the hits before it. *)
  | No_separating_level
      (** No level the candies left can reach shows the hits apart. *)

type refined = {
  hits : MS.hit list;  (** The states left. *)
  observation : MS.observation;
      (** The last reading, as searched ({!Rng_miss_searcher.observed}). *)
  candies_used : int;
      (** The Rare Candies whose reading narrowed the hits (the fork's readings
          past the first); one whose Summary did not read is not counted. *)
  stop : stop;
}
(** What the candies left of a miss. *)

val refine :
  log:(string -> unit) ->
  label:string ->
  ?determined:(MS.observation -> MS.hit list -> bool) ->
  candies ->
  Rng_miss_searcher.t ->
  MS.observation ->
  MS.hit list ->
  refined
(** From a miss's first reading (as searched) and hits: while they are not one
    state nor [determined] (default {!Rng_miss_searcher.determined}, the fork's
    [result_determined]), a candy, the Summary again, the hits that show it.
    Logs each candy under [label]; decides nothing. *)

val calibrate :
  log:(string -> unit) ->
  label:string ->
  species:string ->
  encounter:Rng_miss_calibration.encounter ->
  target:Rng_miss_calibration.target ->
  ?persistence:Rng_miss_calibration.persistence ->
  ?candies:candies ->
  ?on_hits:(Rng_miss_searcher.t -> MS.observation -> MS.hit list -> unit) ->
  Rng_miss_calibration.correction ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rolling_calibrator.t * Frlg_rng.Rolling_calibrator.estimate option
(** {!Rng_miss_calibration.report_and_calibrate}, except that [candies] first
    {!refine} the miss; the hits left are then decided. Without [candies], none
    is used. [on_hits] is told those hits and the last reading. *)
