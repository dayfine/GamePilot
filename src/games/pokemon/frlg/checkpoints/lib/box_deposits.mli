(** What a passed FireRed checkpoint did to the PC boxes and the party, as far
    as its plan says, in plan order: its withdrawals, its deposits to named
    slots ([pc_deposit] with ["to"], {!Frlg_actions.Deposit_target}) and its
    party moves ({!Party_moves}), so a box census read before it can stand for
    the boxes after it. A Pokémon comes into the save only through an action
    that obtains one (a catch, a gift, a revived fossil, a prize), which the
    plan then deposits, evolved or not ([evolve_catch]). An allow-list: any
    other event may leave the boxes unknown. GamePilot's own. *)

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

type withdrawal = {
  species : string;
  from : Frlg_actions.Living_dex_plan.slot option;
      (** The slot [pc_withdraw]'s ["from"] named for it; [None]: the one box
          slot holding the species. *)
}
(** One Pokémon withdrawn into the party. *)

(** One thing a plan did to the boxes or the party. *)
type change =
  | Withdrawn of withdrawal  (** From a box slot to the end of the party. *)
  | Deposited of deposit  (** From the party, or a catch, to a box slot. *)
  | Moved of Party_moves.t  (** Within the party, or to or from a Day Care. *)

val of_plan :
  options:Run_options.t -> Pokemon_engine.Plan.t -> (change list, string) result
(** The plan's changes in plan order ([[]] when it moves no one), or why they
    are not known: a change that may be skipped, a box change with no single
    slot, a catch not deposited or maybe plain (["keep_plain"]), a catch and a
    member brought in of one species, or a swap with a catch in the party. *)
