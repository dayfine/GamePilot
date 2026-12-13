(** Options and program descriptor for [frlg.autostory]: the starter chosen from
    Oak's table (defaulting to Squirtle) plus the Fly slot option. *)

val starter_option : Run_options.declared
(** [--options starter=bulbasaur|charmander|squirtle], defaulting to [squirtle].
*)

val use_mail_glitch_option : Run_options.declared
(** [--options use_mail_glitch=true|false]: Mail Glitch + Lv 100 Lapras carry
    after Safari Zone (default [false] for [squirtle], [true] for [charmander]
    and [bulbasaur]). *)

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
  Descriptor.t
(** Constructs the [frlg.autostory] descriptor with the FRLG registry helper,
    the {!starter_option}, and [fly_slot]. *)
