(** What a passed FireRed checkpoint did to the PC boxes, as far as its plan
    says: the deposits it made to named slots ([pc_deposit] with ["to"],
    {!Frlg_actions.Deposit_target}), so a box census read before it can stand
    for the boxes after it. Any other box change, an event that may change a
    party member's species (an item used on it), a catch the plan does not
    deposit again (a full party sends a catch to a box), or an event that may
    not have run ([skip_if]) leaves the boxes unknown. GamePilot's own. *)

type deposit = {
  species : string;
  target : Frlg_actions.Deposit_target.t;
  shiny : bool option;
      (** [Some true] when it stores a catch made by an RNG catch action (every
          one aims at a shiny); [None] when the plan does not say. *)
  caught : bool;
      (** It stores a member the plan caught; else one the party held before. *)
}
(** One member stored in a named slot. *)

val of_plan :
  options:Run_options.t ->
  Pokemon_engine.Plan.t ->
  (deposit list, string) result
(** The plan's deposits to named slots, in order ([[]] when it changes no box),
    or why its box changes are not known. *)
