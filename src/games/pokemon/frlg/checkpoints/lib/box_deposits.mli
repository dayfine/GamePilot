(** What a passed FireRed checkpoint did to the PC boxes, as far as its plan
    says: its deposits to named slots ([pc_deposit] with ["to"],
    {!Frlg_actions.Deposit_target}), so a box census read before it can stand
    for the boxes after it. A Pokémon comes into the save only through an action
    that obtains one (a catch, a gift, a revived fossil, a prize), which the
    plan then deposits, evolved or not ([evolve_catch]); a party move keeps the
    boxes ({!party_moves}). An allow-list: any other event may leave the boxes
    unknown. GamePilot's own. *)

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

(** A party change no box sees. *)
type party_move =
  | Leaves of string list
      (** [daycare_leave]: the first party member of each species, in order. *)
  | Takes of string
      (** [daycare_take]: this species back, at the end of the party. *)
  | Swaps of int * int  (** [party_swap] of two slots (from 1). *)
  | Swaps_to of string * int
      (** [party_swap]: the first member of the species with the slot's. *)

val party_moves :
  options:Run_options.t ->
  Pokemon_engine.Plan.t ->
  (party_move list, string) result
(** The plan's party moves, in order, or why they are not known: one in a
    branch, one that may be skipped, or a PC move after a swap. *)

type withdrawal = {
  species : string;
  from : Frlg_actions.Living_dex_plan.slot option;
      (** The slot [pc_withdraw]'s ["from"] named for it; [None]: the one box
          slot holding the species. *)
}
(** One Pokémon withdrawn into the party. *)

type changes = {
  withdrawals : withdrawal list;
      (** [pc_withdraw]s of one named species each, or of named slots, in order,
          all before the first deposit. *)
  deposits : deposit list;  (** In order. *)
}
(** What a plan did to the boxes. *)

val none : changes
(** No box changed. *)

val of_plan :
  options:Run_options.t -> Pokemon_engine.Plan.t -> (changes, string) result
(** The plan's withdrawals and its deposits to named slots ({!none} when it
    changes no box), or why its box changes are not known. *)
