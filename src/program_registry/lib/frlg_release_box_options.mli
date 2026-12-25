(** Options and program descriptor for [frlg.release_box]. *)

val options : Run_options.declared list
(** Declared options for [frlg.release_box]: [box]. *)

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
(** Constructs the [frlg.release_box] descriptor using the FRLG registry helper.
*)
