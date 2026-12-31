(** AutoStory's [pc] game action: deposits or withdraws a party/box slot at a
    Pokémon Center PC, ported from the fork's [PokemonFRLG_AutoStoryPcStorage].
    Supports [do] (["deposit"] or ["withdraw"]), [slot] (1..6 on deposit, 1..30
    on withdraw), optional [box] (1..14; targets that box on deposit, while
    withdraw walks the PC boxes by [species] or last deposited species),
    optional [if_present] (skip deposit when the party has fewer than [slot]
    members), and optional [species]. *)

(** Operation performed at the PC. *)
type op =
  | Deposit
      (** Store the party member at [slot] into [box] or the first open box. *)
  | Withdraw
      (** Withdraw a matching Pokémon from the PC boxes into the party. *)

type request = {
  op : op;  (** Deposit or withdraw. *)
  slot : int;
      (** 1-based party slot (1..6) for deposit, or box slot (1..30) for
          withdraw. *)
  box : int option;  (** Optional 1-based PC box (1..14). *)
  if_present : bool;
      (** Skip deposit when the party has fewer than [slot] members. *)
  species : string option;  (** Optional species slug to withdraw. *)
}
(** Decoded arguments of the [pc] action. *)

val decode : Json_field.obj -> (request, string) result
(** Reads and validates [do], [slot], [box], [if_present], and [species]. *)

type game_steps = {
  read_party :
    unit -> (Room_policy.member list, Pokemon_engine.Failure.cause) result;
      (** Reads the party's species by slot from their summaries. *)
  deposit :
    ?boxes:int list ->
    Pc_deposit_steps.target list ->
    (unit, Pokemon_engine.Failure.cause) result;
      (** Deposits targets in one PC session, into [boxes] when given. *)
  withdraw :
    Pc_withdraw_steps.pick list ->
    (string list, Pokemon_engine.Failure.cause) result;
      (** Withdraws one Pokémon per pick from the PC boxes. *)
}
(** Game reads and actions {!run} uses. *)

val run :
  game_steps ->
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  last_deposited:string option ref ->
  request ->
  (unit, Pokemon_engine.Failure.cause) result
(** Executes a [pc] request over [game_steps], updating [party] and
    [last_deposited]. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["pc"]. *)
