(** The Day Care parents' IVs of an ["egg_rng"] plan: the fork's [PARENT_IVS]
    table (PokemonFRLG_EggRng.cpp, [ParentIVsRow]), one row per parent, six
    values from 0 to 31 (HP, Atk, Def, SpA, SpD, Spe). The fork's rows default
    to 31; here a plan that gives neither row gives no parents, and the egg
    search leaves inherited stats free. *)

val decode :
  where:string ->
  Json_field.obj ->
  (Frlg_rng.Egg_search.parents option, string) result
(** ["parent_a_ivs"] and ["parent_b_ivs"], each [[hp, atk, def, spa, spd, spe]]:
    both or neither. *)
