(** How many RNG resets an FRLG RNG step tries when neither
    [--options attempts=N] nor its plan's ["attempts"] sets a number, so a run
    does not stop after one non-shiny try. GamePilot's own: the fork's programs
    take the count from their settings. *)

(** Which RNG step reads ["attempts"]. *)
type kind =
  | Wild  (** [wild_rng]: 12; a dex round-robin sets its own budget. *)
  | Static  (** [static_rng], the roamer's search too: 25. *)
  | Gift  (** [gift_rng]: prizes, gifts, starters, fossils: 25. *)
  | Egg_held  (** [egg_rng] phase held: 99, as most resets find no egg yet. *)
  | Egg_pickup  (** [egg_rng] phase pickup: 20. *)
  | One_shot  (** [egg_rng] prep and hatch: 1. *)

val of_kind : kind -> int
(** The default attempt count of a [kind] of step. *)
