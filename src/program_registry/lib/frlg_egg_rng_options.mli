(** The [frlg.egg_rng] descriptor: a shiny Day Care egg on Four Island, its held
    step and its pickup timed (the [egg_rng] game action). *)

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
(** Constructs it with the FRLG registry helper, the [fly_slot] option (04 flies
    to the Four Island Center) and the [trainer_ids] options. *)
