(** What a passed FireRed checkpoint did to the PC boxes, as far as its plan
    says: its deposits to named slots ([pc_deposit] with ["to"],
    {!Frlg_actions.Deposit_target}), so a box census read before it can stand
    for the boxes after it. A Pokémon comes into the save only through an action
    that obtains one (a catch, a gift, a revived fossil, a prize), which the
    plan then deposits. An allow-list: an event of a kind not known to put no
    Pokémon in a box, a catch the plan does not deposit again, or an event that
    may not have run ([skip_if]) leaves the boxes unknown. GamePilot's own. *)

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
