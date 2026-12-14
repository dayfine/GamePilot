(** What a passed FireRed checkpoint did to the PC boxes, as far as its plan
    says: its deposits to named slots ([pc_deposit] with ["to"],
    {!Frlg_actions.Deposit_target}), so a box census read before it can stand
    for the boxes after it. A Pokémon comes into the save only through an action
    that obtains one (a catch, a gift, a revived fossil, a prize), which the
    plan then deposits; a Day Care move keeps the boxes ({!daycare_moves}). An
    allow-list: any other event may leave the boxes unknown. GamePilot's own. *)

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

(** A member moved between the party and a Day Care, which no box sees. *)
type daycare =
  | Leaves of string list
      (** [daycare_leave]: the first party member of each species, in order. *)
  | Takes of string
      (** [daycare_take]: this species back, at the end of the party. *)

val daycare_moves : Pokemon_engine.Plan.t -> (daycare list, string) result
(** The plan's Day Care moves, in order, or why they are not known: one in a
    branch, or one that may be skipped ([skip_if]). *)

val of_plan :
  options:Run_options.t ->
  Pokemon_engine.Plan.t ->
  (deposit list, string) result
(** The plan's deposits to named slots, in order ([[]] when it changes no box),
    or why its box changes are not known. *)
