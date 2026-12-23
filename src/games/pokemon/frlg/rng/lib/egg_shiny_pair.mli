(** The egg target likeliest to hatch shiny when button timing spreads over a
    few advances: often an aim between two shiny pickup advances close together,
    itself not shiny.

    GamePilot's own, like {!Egg_target.find}: the fork's [EggRng]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) aims at the
    one frame the player typed in. *)

val default_spread : float
(** 2.8: the standard deviation, in advances, of the Switch's pickup landings on
    the target seed. *)

val chance : spread:float -> Egg_target.t -> float
(** The chance that a pickup on the target's seed lands on one of its shiny
    advances: landings normal around the aim with standard deviation [spread],
    each rounded to its advance. The seed's own hit rate is not in it. *)

val find :
  ?spread:float ->
  Egg_search.compatibility ->
  tid_xor_sid:int ->
  held:Egg_search.range ->
  pickup:Egg_search.range ->
  Egg_target.t option
(** The target with the best {!chance} ([spread]: {!default_spread}), its held
    state one that makes an egg ({!Egg_search.egg_held}), its aim at or between
    shiny advances of one pickup seed; on a tie, {!Egg_target.find}'s order. A
    lone shiny advance counts too. [None] when the ranges hold no shiny egg. *)
