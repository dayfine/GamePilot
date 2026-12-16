(** The [daycare_take] game action: facing a Day Care lady (Four Island's,
    across her counter), takes back the member on her list's first row (the one
    left first) and pays her fee, then reads the party: when that member did not
    come back the action fails as [daycare_not_taken]. Args:
    [{"species": "blastoise"}], the member expected; [{"last": true}] when she
    raises only that one (she first asks to raise another: NO). New: the fork
    has no Day Care action. *)

val name : string
(** ["daycare_take"]. *)

type args = { species : string; last : bool }
(** The member expected (a slug), and whether it is the last one she raises. *)

val decode : Json_field.obj -> (args, string) result
(** The args' ["species"] and ["last"] (default false). *)

type game_steps = {
  read_party : unit -> string list;
      (** From the overworld to the overworld: the party's species by slot. *)
  take_back : unit -> unit;
      (** Facing her: YES to return one, her list's first row, YES to her fee,
          and her lines settled back to the overworld. *)
}
(** Game reads and actions {!take} uses. *)

val take :
  game_steps -> string -> (string list, Pokemon_engine.Failure.cause) result
(** Reads the party, takes the member back and reads the party again: [Ok] the
    party now, or [daycare_party_full] (six members, no room) or
    [daycare_not_taken] (the party after is not the one before plus the
    species). *)

val read_party : log:(string -> unit) -> unit -> string list
(** From the overworld to the overworld: the party's species by slot off their
    summaries, ["egg"] for an egg ({!Party_species.egg}). *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["daycare_take"]; [party] gains the member taken. *)
