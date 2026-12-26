(** Where [pc_deposit]'s ["to"] stores: one member in a box slot or in the
    species' living-dex slot ({!Living_dex_plan.living_dex_slot}: dex #1-#150 in
    Boxes 8-12, the FRLG species past #151 in Boxes 5-7, Unown B to Z in Box 7),
    placed by {!Party_to_box}; or any number in the first empty slots of the
    boxes named, for throwaway catches (Box 4, the intake box, then the holding
    boxes). Boxes 13-14 are kept for ACE ({!Living_dex_plan.reserved_boxes}).
    Pure. *)

(** Where the member goes. *)
type t =
  | Slot of Living_dex_plan.slot
      (** [{"box": 9, "pos": 13}]: Box 1..12, row-major position 0..29. *)
  | Boxes of int list
      (** [{"box": 4}] or [{"boxes": [4, 1, 2]}]: the first empty slots of the
          first with room, in the order given, by the PC's own deposit
          ({!Pc_deposit_steps.start_targets}); fails when all are full. *)
  | Living_dex
      (** ["living_dex"]: the slot of the member's species; a held one fails, no
          other box is tried. *)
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
    and [{"boxes"}] need a deposit of exactly one member. *)

val for_stand_in : open_stage:string option -> t -> t
(** Where a catch that stood in for the plan's species goes
    ({!Party_roster.stand_in}): the living-dex slot its own line has open, else
    its species'; a named slot or box as it is. *)

type choice = {
  slot : Living_dex_plan.slot;
  stage : string option;
      (** The species whose living-dex slot it is; [None] for a named slot. *)
}
(** One slot a deposit may use. *)

val choice :
  Frlg_text.Species_names.t ->
  string ->
  t ->
  (choice, Pokemon_engine.Failure.cause) result
(** The one slot for a member of this species: the named slot, the species'
    living-dex slot, or for [Stage] that stage's. [no_living_dex_slot] (repeats)
    when there is none (Mew), [unown_letter_unknown] (repeats) for a bare
    ["unown"]; [box_deposit] for [Boxes], whose slot the game picks. *)

val no_slot : string -> Pokemon_engine.Failure.cause
(** [no_living_dex_slot] (repeats): the species has no slot to store in. *)

val choice_text : choice -> string
(** ["Box 9 pos 14"] or ["alakazam's living-dex slot Box 10 pos 5"]: for logs.
*)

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
