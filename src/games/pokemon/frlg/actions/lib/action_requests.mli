(** FireRed's shared game actions as the plans name them, each with its args
    read and checked before anything is pressed. Pure: {!Game_actions} performs
    them. *)

type identity = {
  species : string option;
  slot : int option;  (** From 1, as the party is read before the deposit. *)
  knows : string list;  (** Moves its summary reads; [[]]: any. *)
}
(** One member by who it is, not by which of its species the PC finds: its slot,
    or its species and a move only it knows (of two Parasect, the one with
    Spore). *)

(** Which two party members [party_swap] exchanges. *)
type swap =
  | By_species of string * int  (** [species] and [target_slot]. *)
  | By_identity of identity * int
      (** Member matched by [knows] (and optional [species]) and [target_slot].
      *)
  | Slots of int * int  (** [slot_a] and [slot_b]. *)

(** The members a PC deposit stores. *)
type deposit =
  | Members of string list
      (** These species, in order; each the last member of its species. *)
  | Any_present of string list
      (** Every member of these species, maybe none ([if_present]): no start
          need, and nothing is counted on to leave. *)
  | Identified of identity list  (** These members, in order. *)
  | Holding_no_mail
      (** The first member, slot 1 first, whose party mark is not Mail: the one
          member the PC takes when the others hold Mail. *)

(** Each action with the args a plan gives it. *)
type t =
  | Mart of Mart_plan.t  (** [mart]: see {!Mart_plan.t}. *)
  | Use_item of {
      item : string;
      on : Action_args.member option;
      if_held : bool;
          (** ["if_held": true]: none in the bag is not a failure; the event
              goes on without it (a repel that only helps). *)
    }
      (** [use_item]: ["item"], and ["species"] or ["target_slot"] for an item
          used on a member. *)
  | Give_bag_item of { item : string; to_ : Action_args.member }
      (** [give_bag_item]: ["item"], and ["species"] or ["target_slot"]. *)
  | Party_swap of swap
      (** [party_swap]: ["species"] and/or ["knows"] with ["target_slot"], or
          ["slot_a"] and ["slot_b"]. *)
  | Mart_sell of Mart_sell.t
  | Buy_coins of Game_corner.purchase  (** [buy_coins]: ["coins"]. *)
  | Redeem_prize_mon of int  (** [redeem_prize_mon]: ["slot"] from 0. *)
  | Ingame_trade of { offer : string; receive : string option }
      (** [ingame_trade]: ["species"] offered, optional ["receive"]. *)
  | Spin_for_encounter of { max_batches : int }
      (** [spin_for_encounter]: optional ["max_batches"]. *)
  | Cut_tree of Grid_geometry.Direction.t  (** [cut_tree]: ["direction"]. *)
  | Surf
      (** [surf], no args: start surfing on the water tile the player faces
          ({!Surf}). *)
  | Verify_mail_glitch of Action_args.member
      (** [verify_mail_glitch]: ["species"] or ["target_slot"]. *)
  | Pc_deposit of deposit * Deposit_target.t option
      (** [pc_deposit], facing a Pokémon Center's PC ({!Pc_deposit}):
          ["species"], a list (["evolved"]: {!Evolve_catch.stored_as});
          ["members"], by ["target_slot"] or ["species"] and ["knows"]; or
          ["member"]: ["holding_no_mail"]. ["to"] for one: {!Deposit_target}. *)
  | Pc_withdraw of Pc_withdraw_args.t
      (** [pc_withdraw] ({!Box_to_party}): withdraw from named ["from"] slots
          for each ["species"], or walk from Box 1 or ["box"] (skipping
          living-dex slots unless ["from_living_dex"]); optional ["holding"].
          See {!Pc_withdraw_args}. *)
  | Pick_up_item of string
      (** [pick_up_item]: ["item"], the hidden item or item ball the player
          faces: a talk that names what it gains, so a pre-flight counts it. *)
  | Read_caught of { at_least : int option }
      (** [read_caught]: optional ["at_least"]: the count of species caught,
          read off the Trainer Card ({!Trainer_card_caught}); fails below it. *)
  | Register_item of string
      (** [register_item]: ["item"], a key item registered on SELECT
          ({!Register_item}): a toggle, so it unregisters one registered. *)
  | Heal_party of Party_heal.config
      (** [heal_party]: read party HP and status and use status/HP items only on
          members that need them ({!Party_heal}). *)
  | Wait_free_control
      (** [wait_free_control], no args: wait out a silent cutscene by probing
          START until the Start menu opens, then close it
          ({!Talk.wait_free_control}). *)

val names : string list
(** The action names {!decode} accepts, used to validate plan action names and
    suggest close matches on typos. *)

val default_spin_batches : int
(** ["spin_for_encounter"]'s ["max_batches"] when left out: 25. *)

val decode :
  ?options:Run_options.t ->
  Mart_plan.stocks ->
  string ->
  Json_field.obj ->
  (t, Pokemon_engine.Failure.cause) result
(** The action of that name with its args (see {!t}); [bad_args] naming the
    field, or [unknown_action]. [options] set a ["mart"]'s quantities
    ({!Mart_plan.apply_options}) and ["buy_coins"]' coins. *)

val deposit_species : deposit -> string list
(** The species a deposit names, in order; none for {!Any_present} and
    {!Holding_no_mail}. *)

val deposit_count : deposit -> int
(** How many members it stores. *)

val identity_text : identity -> string
(** ["parasect (slot 6) knowing spore"]: the parts it names. *)

val to_string : t -> string
(** One line, for logs and tests. *)
