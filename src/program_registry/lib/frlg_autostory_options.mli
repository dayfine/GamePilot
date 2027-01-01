(** Options and program descriptor for [frlg.autostory]: the starter chosen from
    Oak's table (defaulting to Squirtle), the Fly slot option, and the Switch
    run's SID Finder and Starter RNG with theirs. *)

val starter_option : Run_options.declared
(** [--options starter=bulbasaur|charmander|squirtle], defaulting to [squirtle].
*)

val use_mail_glitch_option : Run_options.declared
(** [--options use_mail_glitch=true|false]: Mail Glitch + Lv 100 Lapras carry
    after Safari Zone (default [true]; [false] allowed for [squirtle]). *)

val game_option : Run_options.declared
(** [--options game=firered|leafgreen] (default [firered]): the Switch HOME tile
    and the RNG seed table. *)

val sid_finder_option : Run_options.declared
(** [--options sid_finder=true|false] (default [false]): 01.02b starts a new
    game over the first save, runs the SID Finder and keeps the ids for the
    console. *)

val starter_rng_option : Run_options.declared
(** [--options starter_rng=true|false] (default [false]): 01.05b takes the
    starter by Gift RNG. *)

val snorlax_rng_option : Run_options.declared
(** [--options snorlax_rng=true|false] (default [false]): 11.01b catches Route
    16's Snorlax shiny by Static RNG in place of running from it. *)

val pre_brock_catches_option : Run_options.declared
(** [--options pre_brock_catches=0..2] (default [0]): wild Pokémon caught in
    Viridian Forest before Pewter Gym (with extra Poké Balls bought in 02.03).
*)

val program :
  (id:string ->
  name:string ->
  category:Descriptor.category ->
  description:string ->
  dir:string ->
  backends:Descriptor.backend list ->
  ?options:Run_options.declared list ->
  unit ->
  Descriptor.t) ->
  fly_slot:Run_options.declared ->
  trainer_ids:Run_options.declared list ->
  Descriptor.t
(** Constructs the [frlg.autostory] descriptor with the FRLG registry helper,
    the {!starter_option}, [fly_slot], {!sid_finder_option},
    {!starter_rng_option} and {!snorlax_rng_option} with the SID Finder's
    options, Gift RNG's rare candy option and [trainer_ids]. *)
