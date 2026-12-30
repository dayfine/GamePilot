(** Options and program descriptor for [frlg.living_dex_tour]. *)

val options : Run_options.declared list
(** Declared options for [frlg.living_dex_tour]: the boxes and the seconds. *)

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
  Descriptor.t
(** Constructs the [frlg.living_dex_tour] descriptor using the FRLG registry
    helper. *)
