(** Where [pc_deposit]'s ["to"] stores: one member in a box slot or in the
    species' living-dex slot ({!Living_dex_plan.living_dex_slot}: dex #1-#150 in
    Boxes 8-12, the FRLG species past #151 in Boxes 5-7), placed by
    {!Party_to_box}; or any number in a box's first empty slots, for throwaway
    catches (Box 4, the intake box). Boxes 13-14 are kept for ACE
    ({!Living_dex_plan.reserved_boxes}). Pure. *)

(** Where the member goes. *)
type t =
  | Slot of Living_dex_plan.slot
      (** [{"box": 9, "pos": 13}]: Box 1..12, row-major position 0..29. *)
  | Box of int
      (** [{"box": 4}]: the box's first empty slots, by the PC's own deposit
          ({!Pc_deposit_steps.start_targets}); fails when it is full. *)
  | Living_dex  (** ["living_dex"]: the slot of the member's species. *)
  | Living_dex_if_free
      (** ["living_dex_if_free"]: the first empty of the species' slot and its
          later stages' ({!Living_dex_evolutions.later_stages}; Larvitar #2 in
          Pupitar's, to evolve later); else the PC's own deposit. *)
  | Stage of string
      (** ["living_dex_stage"] under [--options stage] (Dex Collection's copy
          meant for a later stage, {!Evolve_catch.stage_declared}): exactly that
          species' slot, whatever stage the member reached (a Kadabra in
          Alakazam's, waiting for a trade). Without the option it reads as
          [Living_dex]. Never another slot: a held one fails. *)

val decode :
  ?stage:string ->
  where:string ->
  members:int ->
  Json_field.obj ->
  (t option, string) result
(** ["to"], when given ([stage]: the run's [--options stage]); all but [{"box"}]
    need a deposit of exactly one member. *)

type choice = {
  slot : Living_dex_plan.slot;
  stage : string option;
      (** The species whose living-dex slot it is; [None] for a named slot. *)
}
(** One slot a deposit may use. *)

val choices :
  Frlg_text.Species_names.t ->
  Living_dex_evolutions.t ->
  string ->
  t ->
  (choice list, Pokemon_engine.Failure.cause) result
(** The slots for a member of this species, to try in order: the named slot; the
    species' living-dex slot; for [living_dex_if_free], that slot then each
    later stage's that has one; for [Stage], that stage's slot alone.
    [no_living_dex_slot] (repeats) when there is none (Mew); [box_deposit] for
    [Box], whose slot the game picks. *)

val no_slot : string -> Pokemon_engine.Failure.cause
(** [no_living_dex_slot] (repeats): the species has no slot to store in. *)

val choice_text : choice -> string
(** ["Box 9 pos 14"] or ["pupitar's living-dex slot Box 6 pos 29"]: for logs. *)

val fallback :
  t ->
  Pc_deposit_steps.target list ->
  Pokemon_engine.Failure.cause ->
  Pc_deposit_steps.target list option
(** For [living_dex_if_free] whose slot did not take the member
    ({!Party_to_box.run}'s failure), the member to store next: in the next
    {!choices} slot, else by the PC's own deposit; [None] for any other target
    or failure. *)

val suffix : t option -> string
(** [""], [", to Box 9 pos 14"], [", to Box 4's first empty slot"] or
    [", to its living-dex slot"]: for logs. *)

val exact_slot_failed :
  Pc_deposit_steps.target ->
  string ->
  Pokemon_engine.Failure.cause ->
  Pokemon_engine.Failure.cause
(** [cause] for the slot named by the string that did not take the member,
    naming it: the deposit stores it nowhere else. *)
