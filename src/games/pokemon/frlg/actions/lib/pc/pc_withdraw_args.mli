(** [pc_withdraw]'s args: optional ["species"], one or a list; optional
    ["holding"]: ["nothing"] (default) or ["anything"]; optional ["box"]
    (1..14), the box to walk first; optional ["from_living_dex"] (default
    false): a Pokémon in its own living-dex slot may be taken; optional
    ["from"]: one slot [{"box": 6, "pos": 2}] per species named, in order (box
    1..14, pos 0..29 row-major, as the living-dex file numbers them), each taken
    straight from its slot instead of walking the boxes; or
    ["spare_from_options"] ({!of_args}). *)

type t = {
  picks : Pc_withdraw_steps.pick list;
      (** One pick per species named, or one for any Pokémon when none is. *)
  box : int option;  (** The box to walk first; [None]: Box 1. *)
  from_living_dex : bool;  (** {!Box_to_party.request}'s. *)
  slots : Living_dex_plan.slot list;
      (** The slot of each pick, in order, from ["from"] or the run's options;
          [[]]: walk the boxes. *)
}
(** A [pc_withdraw]: what to take, and either the named slots to take them from
    or the box to walk first and whether living-dex slots may give. *)

val of_args :
  ?options:Run_options.t -> where:string -> Json_field.obj -> (t, string) result
(** The args read, or why not. With ["spare_from_options": true] the one
    species' slot is the run's options [box] and [position] (0..29), refused
    when it is the species' living-dex slot; neither given, the boxes are
    walked, which passes that slot. *)

val describe : t -> string
(** The request in words, for a log line. *)
