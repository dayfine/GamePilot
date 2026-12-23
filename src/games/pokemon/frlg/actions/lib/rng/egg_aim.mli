(** Which egg an ["egg_rng"] plan aims at: the soonest shiny one, or an aim
    between two shiny pickup advances close together. GamePilot's own: the
    fork's [EggRng]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) takes its
    target's frames as options. *)

type ranges = {
  held_seed : int;
  held_advances : int * int;
  pickup_seeds : int list;
  pickup_advances : int * int;
}
(** Where a pair is searched for: seeds the console's calibration reaches. *)

type t = { choice : Frlg_rng.Egg_target.aim; pair : ranges option }
(** The aim chosen, and the plan's ranges for a pair. *)

val single : t
(** The soonest shiny egg, no pair ranges. *)

val decode :
  options:Run_options.t ->
  where:string ->
  timed:bool ->
  Json_field.obj ->
  (t, string) result
(** The run's ["aim"] option ([single], the default, or [pair]) and the args'
    ["pair"]: ["held_seed"] (hex), ["held_advances"] ([[min, max]]),
    ["pickup_seeds"] and ["pickup_advances"]. {!single} for a phase that is not
    [timed] on an egg. *)

val find :
  t ->
  Frlg_rng.Egg_search.compatibility ->
  tid_xor_sid:int ->
  seeds:int array ->
  held:int option * (int * int) ->
  pickup:int option * (int * int) ->
  (Frlg_rng.Egg_target.t, string) result
(** The target over the table's [seeds]. A single is searched for in the plan's
    own pins and ranges, [held] and [pickup]; a pair in the pair's, but on the
    one held frame [held] pins, if it does. An error when there is none, or no
    ranges for a pair. *)
