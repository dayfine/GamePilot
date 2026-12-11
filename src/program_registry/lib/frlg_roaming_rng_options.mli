(** Options and program descriptor for [frlg.roaming_rng]: the roamer target,
    the Fly user's slot, the low-level lead, the Master Ball's row and the
    trainer IDs. *)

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
(** Constructs the [frlg.roaming_rng] descriptor with the FRLG registry helper,
    the [fly_slot] option and the [trainer_ids] options. *)
