(** FireRed's shared game actions as the plans name them, each with its args
    read and checked before anything is pressed. Pure: {!Game_actions} performs
    them. *)

type swap = By_species of string * int | Slots of int * int

type identity = {
  species : string option;
  slot : int option;  (** From 1, as the party is read before the deposit. *)
  knows : string list;  (** Moves its summary reads; [[]]: any. *)
}
(** One member by who it is, not by which of its species the PC finds: its slot,
    or its species and a move only it knows (of two Parasect, the one with
    Spore). *)

(** The members a PC deposit stores. *)
type deposit =
  | Members of string list
      (** These species, in order; each the last member of its species. *)
  | Identified of identity list  (** These members, in order. *)
  | Holding_no_mail
      (** The first member, slot 1 first, whose party mark is not Mail: the one
          member the PC takes when the others hold Mail. *)

type t =
  | Mart of Mart_plan.t
  | Use_item of { item : string; on : Action_args.member option }
  | Give_bag_item of { item : string; to_ : Action_args.member }
  | Party_swap of swap
  | Mart_sell of Mart_sell.t
  | Buy_coins of Game_corner.purchase
  | Redeem_prize_mon of int
  | Ingame_trade of { offer : string; receive : string option }
  | Spin_for_encounter of { max_batches : int }
  | Cut_tree of Grid_geometry.Direction.t
  | Surf  (** Start surfing on the water tile the player faces. *)
  | Verify_mail_glitch of Action_args.member
  | Pc_deposit of deposit
  | Pc_withdraw of Pc_withdraw_steps.pick list
      (** One Pokémon for each pick (not empty), each the first in the box the
          PC opens on that its pick takes, in one PC session. *)
  | Pick_up_item of string
  | Read_caught of { at_least : int option }
  | Register_item of string
      (** A key item registered on SELECT ({!Register_item}): a toggle, so it
          unregisters an item already registered. *)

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
(** The action of that name with its args; [bad_args] naming the field, or
    [unknown_action]. The args:
    - [mart]: see {!Mart_plan.t}.
    - [use_item]: ["item"], and ["species"] or ["target_slot"] for an item used
      on a member.
    - [give_bag_item]: ["item"], and ["species"] or ["target_slot"].
    - [party_swap]: ["species"] and ["target_slot"], or ["slot_a"] and
      ["slot_b"].
    - [buy_coins]: ["coins"]. [redeem_prize_mon]: ["slot"] from 0.
    - [ingame_trade]: ["species"] offered, optional ["receive"].
    - [spin_for_encounter]: optional ["max_batches"].
    - [cut_tree]: ["direction"].
    - [surf]: no args: start surfing on the water tile the player faces
      ({!Surf}).
    - [verify_mail_glitch]: ["species"] or ["target_slot"].
    - [pc_deposit]: ["species"], a list of the members to store, or ["members"],
      a list of members each named by ["target_slot"] (and ["species"], checked
      on the PC) or by ["species"] and ["knows"] ({!Identified}), or ["member"]:
      ["holding_no_mail"] ({!Holding_no_mail}), facing a Pokémon Center's PC
      ({!Pc_deposit}).
    - [pc_withdraw]: optional ["species"]: the first Pokémon (of that species,
      when given) in the box the PC opens on moved into the party, facing a
      Pokémon Center's PC ({!Pc_withdraw}); a list of species withdraws one of
      each in the one PC session ({!Pc_withdraw.withdraw_all}). Optional
      ["holding"]: ["nothing"] (the default: one holding an item is passed) or
      ["anything"] (one holding an item is taken too, for an evolution).
    - [pick_up_item]: ["item"], the item the player faces (a hidden item, an
      item ball): a talk, as the plan's [talk] event, that names what it gains
      so a pre-flight counts it ({!Frlg_checkpoints.Plan_needs}).
    - [read_caught]: optional ["at_least"]: the count of species caught, read
      off the Trainer Card ({!Trainer_card_caught}) and logged; below [at_least]
      it fails.
    - [register_item]: ["item"], a key item (["super-rod"]) registered on SELECT
      ({!Register_item}). Not idempotent: on a save where it is registered
      already, it unregisters it. *)

val deposit_species : deposit -> string list
(** The species a deposit names, in order; none for {!Holding_no_mail}. *)

val deposit_count : deposit -> int
(** How many members it stores. *)

val identity_text : identity -> string
(** ["parasect (slot 6) knowing spore"]: the parts it names. *)

val to_string : t -> string
(** One line, for logs and tests. *)
