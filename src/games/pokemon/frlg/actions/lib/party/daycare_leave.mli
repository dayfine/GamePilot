(** The [daycare_leave] game action: facing a Day Care lady (Four Island's,
    across her counter), leaves one or two party members with her, each picked
    from its slot on the party as read, then reads the party again: a member
    still in it fails the action as [daycare_not_left]. Args:
    [{"species": ["blastoise", "ditto"]}], one or two slugs. New: the fork has
    no Day Care action. *)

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

val ditto_there_key : string
(** ["ditto_there"], the arg {!ditto_there} reads. *)

val ditto_there : Json_field.obj -> (bool, string) result
(** Whether the run takes the Ditto to be at the Day Care already; [false] when
    left out. *)

val party_after : string list -> string list -> string list
(** [party_after party species]: the party with the first member of each species
    gone, in order. Pure. *)

type game_steps = {
  read_party : unit -> string list;
      (** From the overworld to the overworld: the party's species by slot. *)
  open_party : unit -> unit;
      (** Facing her: her offer taken (A, YES) to the party. *)
  store : slot:int -> string -> unit;
      (** On the party: the slot's menu, then STORE until the party closes. *)
  to_next_party : unit -> unit;
      (** After a store: A through her lines to the party for a second member.
      *)
  settle : unit -> unit;  (** Her last lines settled back to the overworld. *)
}
(** Game reads and actions {!leave} uses. *)

val leave :
  ditto_there:bool ->
  game_steps ->
  string list ->
  (string list, Pokemon_engine.Failure.cause) result
(** Leaves each species ({!pick_slots}): [Ok] the party read after. With nothing
    left: [daycare_ditto_in_party] (a Ditto in it despite [ditto_there]) or
    [daycare_no_member] (a species not in it). [daycare_not_left]: the party
    after is not {!party_after}. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["daycare_leave"]; [party] loses the members left. *)
