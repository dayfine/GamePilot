(** Where [pc_deposit]'s ["to"] stores its one member: a box slot, or the
    species' living-dex slot ({!Living_dex_plan.living_dex_slot}: dex #1-#150 in
    Boxes 8-12, the FRLG species past #151 in Boxes 5-7), placed by
    {!Party_to_box}. Boxes 13-14 are kept for ACE
    ({!Living_dex_plan.reserved_boxes}). Pure. *)

(** Where the member goes. *)
type t =
  | Slot of Living_dex_plan.slot
      (** [{"box": 9, "pos": 13}]: Box 1..12, row-major position 0..29. *)
  | Living_dex  (** ["living_dex"]: the slot of the member's species. *)
  | Living_dex_if_free
      (** ["living_dex_if_free"]: that slot when it is empty, else (or when the
          species has none) the PC's own deposit to the first box with room. *)

val decode :
  where:string -> members:int -> Json_field.obj -> (t option, string) result
(** ["to"], when given; it needs a deposit of exactly one member. *)

val slot :
  Frlg_text.Species_names.t ->
  string ->
  t ->
  (Living_dex_plan.slot, Pokemon_engine.Failure.cause) result
(** The slot for a member of this species; [no_living_dex_slot] (repeats) for a
    species past #150, Mew included. *)

val fallback :
  t ->
  Pc_deposit_steps.target list ->
  Pokemon_engine.Failure.cause ->
  Pc_deposit_steps.target list option
(** For [living_dex_if_free] whose slot did not take the member
    ({!Party_to_box.run}'s failure), what the PC's own deposit stores instead;
    [None] for any other target or failure. *)

val suffix : t option -> string
(** [""], [", to Box 9 pos 14"] or [", to its living-dex slot"]: for logs. *)
