(** The Seagallop from Vermilion or a Sevii Islands harbor: the sailor's list of
    islands and the crossing, the story's ["ferry"] game action. Not in the
    fork; from pokefirered data/scripts/seagallop.inc, data/maps/*/scripts.inc,
    src/script_menu.c and src/seagallop.c. With the Rainbow Pass every place
    from every harbor (both destination pages); without it One and Two Island's
    lists and Vermilion's; Navel Rock and Birth Island with a ticket. Not read:
    the lists with VERMILION before the Pass, Three Island's without it. *)

type island = {
  name : string;  (** The island as a plan names it: ["TwoIsland"]. *)
  harbor : string;  (** Its harbor map: ["TwoIsland_Harbor"]. *)
}
(** One Sevii island and its harbor map. *)

type choice = {
  list : Frlg_readers.Script_menu.t;  (** A list the sailor may show. *)
  row : int;
      (** The island's row on it, from 0 at the top, or the row that opens
          [next]. *)
  next : choice option;
      (** The list that row opens (page 0's OTHER: page 1; Vermilion's SEVII
          ISLANDS: page 0), where the island is chosen on. *)
}
(** Where the island is on one of the sailor's lists. *)

type trip = {
  from : string;
      (** The harbor's map: ["OneIsland_Harbor"], or ["VermilionCity"]. *)
  to_ : island;  (** The island sailed to, and its harbor map. *)
  choices : choice list;
      (** The lists the sailor may show for it, in the order read: which one
          depends on the tickets held. *)
}
(** One Seagallop crossing. *)

val islands : (string * island list) list
(** Each harbor whose list without the Rainbow Pass is read, and its islands,
    top first (EXIT follows). With the Pass the destination pages are read at
    Vermilion and every Sevii harbor; Navel Rock and Birth Island only to and
    from ["VermilionCity"], with a ticket. *)

val trip_of_args :
  from:string option ->
  Json_field.obj ->
  (trip, Pokemon_engine.Failure.cause) result
(** A ["ferry"] action's ["to"], sailed from the harbor the player stands in
    ([from], the reckoned map); [bad_args] when that harbor's list is not read
    or does not have the island. *)

val arrival : trip -> Pokemon_engine.Pose.observed
(** Where the crossing leaves the player (sSeagallopSpawnLocations): (8, 5) of
    the island's harbor, above its sailor, facing south (Navel Rock's and Birth
    Island's too); (23, 32) of Vermilion's pier, its facing not known. *)

val sail : log:(string -> unit) -> trip -> unit
(** Facing the sailor: A, pages turned until a list shows, its cursor moved to
    the island, A, the crossing settled. Fails as [no_seagallop_list] (no list,
    or its cursor stuck), [seagallop_list_open], or the settle's cause. *)

val run :
  log:(string -> unit) ->
  from:string option ->
  Json_field.obj ->
  (Pokemon_engine.Pose.observed, Pokemon_engine.Failure.cause) result
(** The ["ferry"] action: {!trip_of_args}, then {!sail}; its {!arrival} when it
    passed. *)
