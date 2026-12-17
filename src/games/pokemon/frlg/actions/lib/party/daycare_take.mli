(** The [daycare_take] game action: facing a Day Care lady (Four Island's,
    across her counter), takes back a member from her list (row 1 or 2) or the
    last one she raises and pays her fee, then reads the party: when that member
    did not come back the action fails as [daycare_not_taken]. Args:
    [{"species": "blastoise"}], optional [{"row": 1 | 2}] (default 1), and
    [{"last": true}] when she raises only one (cannot be combined with
    [{"row": 2}]). New: the fork has no Day Care action. *)

val name : string
(** ["daycare_take"]. *)

type args = {
  species : string;  (** Expected species slug. *)
  row : int;  (** List row to pick: [1] (default) or [2]. *)
  last : bool;  (** True when only one Pokémon is in the Day Care. *)
}
(** Decoded arguments of [daycare_take]. *)

val decode : Json_field.obj -> (args, string) result
(** Reads ["species"], optional ["row"] (1 or 2, default 1) and optional
    ["last"] (default false); rejects invalid rows and [last = true] with
    [row = 2]. *)

type game_steps = {
  read_party : unit -> string list;
      (** From the overworld to the overworld: the party's species by slot. *)
  take_back : unit -> unit;
      (** Facing her: takes the requested member back, pays her fee and settles
          her lines back to the overworld. *)
}
(** Game reads and actions {!take} uses. *)

val take :
  game_steps -> string -> (string list, Pokemon_engine.Failure.cause) result
(** Reads the party, takes the member back and reads the party again: [Ok] the
    party now, or [daycare_party_full] (six members, no room) or
    [daycare_not_taken] (the party after is not the one before plus the
    species). *)

val take_back : log:(string -> unit) -> row:int -> last:bool -> unit -> unit
(** Facing her: takes back row [row] (1 or 2) from her list, or the sole Pokémon
    when [last] is true, pays her fee and settles back to the overworld. *)

val read_party : log:(string -> unit) -> unit -> string list
(** From the overworld to the overworld: the party's species by slot off their
    summaries, ["egg"] for an egg ({!Party_species.egg}). *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["daycare_take"]; [party] gains the member taken. *)
