(** Options and program descriptor for [frlg.tyrogue_evolution]. *)

val options : Run_options.declared list
(** Where the spare Tyrogue is ([from], [box], [position]) and what the shopping
    trip buys ([protein], [iron]). *)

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
(** Constructs the descriptor with the FRLG registry's helper and its [fly_slot]
    option. *)
