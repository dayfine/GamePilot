(** What an egg RNG plan's held phase does on the commit rule, from the run's
    options ["held_save"] and ["held_check"] or the plan's args of those names.
    GamePilot's own: the fork
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) always saves
    and always hatches a test egg. *)

val decode :
  where:string ->
  options:Run_options.t ->
  Json_field.obj ->
  (Egg_held_phase_types.commit, string) result
(** ["held_save"] no: [Log_only], whatever ["held_check"] says; yes (the
    default): [Save], or [Save_and_check] with ["held_check"] yes. *)
