(** The [daycare_take] game action: facing a Day Care lady (Four Island's,
    across her counter) who raises two, takes one back and pays her fee, then
    reads the party: a member that did not come back fails the action as
    [daycare_not_taken]. Args: [{"species": "ditto", "row": 1}], the member and
    its row on her list (0 the first left). New: the fork has no Day Care
    action. *)

val name : string
(** ["daycare_take"]. *)

type args = { species : string; row : int }
(** The member taken back and its row on her list, from 0. *)

val decode : Json_field.obj -> (args, string) result
(** The args' ["species"] (a slug) and ["row"] (0 or 1). *)

type game_steps = {
  read_party : unit -> string list;
      (** From the overworld to the overworld: the party's species by slot. *)
  take_back : row:int -> unit;
      (** Facing her: YES to return one, the row on her list, YES to her fee,
          and her lines settled back to the overworld. *)
}
(** Game reads and actions {!take} uses. *)

val take :
  game_steps -> args -> (string list, Pokemon_engine.Failure.cause) result
(** Reads the party, takes the member back and reads the party again: [Ok] the
    party now, or [daycare_party_full] (six members, no room) or
    [daycare_not_taken] (the party after is not the one before plus the
    species). *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["daycare_take"]; [party] gains the member taken. *)
