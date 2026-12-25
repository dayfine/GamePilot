(** Options and program descriptors for [frlg.roaming_rng] (the roamer target,
    the tries, the Fly user's slot, the low-level lead, the Master Ball's row
    and the trainer IDs) and for [frlg.roamer_catcher], which trains its catch's
    Haunter. *)

val roaming_rng :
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
  attempts:Run_options.declared ->
  trainer_ids:Run_options.declared list ->
  Descriptor.t
(** Constructs the [frlg.roaming_rng] descriptor with the FRLG registry helper,
    the [fly_slot] and [attempts] options and the [trainer_ids] options. *)

val catcher :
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
(** The [frlg.roamer_catcher] descriptor: the roamer catch's Lv 100 Haunter with
    Mean Look, trained on its own, the [fly_slot] option its only one. *)

val programs :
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
  attempts:Run_options.declared ->
  trainer_ids:Run_options.declared list ->
  Descriptor.t list
(** {!roaming_rng} then {!catcher}, in the registry's order. *)
