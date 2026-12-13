(** The [daycare_leave] game action: facing a Day Care lady (Four Island's,
    across her counter), leaves one or two party members with her. A and YES to
    "Would you like us to raise one?", A to the party, the member's slot picked
    on the party as read, STORE, then A to her second offer and the party again,
    or the talk settled after the last. Args:
    [{"species": ["blastoise", "ditto"]}], one or two slugs. New: the fork has
    no Day Care action. The party is read first, so the slots are the ones the
    game shows. *)

val name : string
(** ["daycare_leave"]. *)

val max_members : int
(** 2: the Day Care raises two. *)

val pick_slots : string list -> string list -> (int list, string) result
(** [pick_slots party species]: the slot (from 1) each species is picked from,
    in order, as the party menu shows it after the ones before have gone; the
    first member of a species is the one picked. An error names a species the
    party lacks, or more than {!max_members} species. Pure. *)

val decode : Json_field.obj -> (string list, string) result
(** The args' ["species"]: one slug or a list of one or two. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["daycare_leave"]; [party] loses the members left. *)
