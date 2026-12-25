(** How the ["wild_rng"] action triggers its wild encounter after the RNG reset,
    and which encounter table it searches: the plan's ["method"] at its
    ["location"]. Split from {!Wild_rng_plan}, which re-exports it. *)

(** The encounter's trigger. *)
type t =
  | Grass  (** Sweet Scent in tall grass or indoor encounter floors. *)
  | Surf  (** Sweet Scent while surfing on water. *)
  | Good_rod  (** Registered Good Rod ([Select]) facing water + bite A. *)
  | Super_rod  (** Registered Super Rod ([Select]) facing water + bite A. *)
  | Safari of Safari_zone_presses.t
      (** Sweet Scent in a Safari Zone grass area after the gate's dialog and
          the walk planned there ({!Safari_zone_presses}): ["grass"] at a Safari
          location. *)

val is_fishing : t -> bool
(** [true] for [Good_rod] and [Super_rod] (registered rod cast + bite A). *)

val to_string : t -> string
(** ["grass"], ["surf"], ["good_rod"], ["super_rod"], or ["safari_<area>"]
    (["safari_center"]). *)

val table_kind : t -> string
(** The encounter-slots table it searches: ["grass"] (a Safari area's too),
    ["surfing"], ["goodrod"] or ["superrod"]. *)

val safari_route_ms : t -> int option
(** A Safari Zone target's presses before Sweet Scent, in ms
    ({!Safari_zone_presses.duration_ms}); [None] for the others. *)

val decode : where:string -> Json_field.obj -> (t, string) result
(** Reads optional ["method"] (["grass"] | ["surf"] | ["good_rod"] |
    ["super_rod"], default [Grass]), whatever the location. *)

val hunt_kind : Json_field.obj -> Hunt_defaults.kind
(** The kind of hunt the args' ["method"] and ["location"] make; [Grass_or_surf]
    when they do not read. *)

val at_location : where:string -> location:string -> t -> (t, string) result
(** [Grass] at a Safari Zone location is [Safari] of its area, as the fork picks
    its Safari targets by location, with its walk planned on the maps (an error
    when that fails); the Safari Zone's other methods are an error (not ported);
    elsewhere the method is kept. *)

val safari_catch :
  where:string ->
  species:string ->
  Capture_plan.t ->
  t ->
  ( (Pokemon_catch.Catch_state.policy * Battle_catch_steps.config) option,
    string )
  result
(** A [Safari] method's catch: throws only (no moves, no party), each turn the
    species' table's ({!Safari_turns}), up to 60 turns; [None] elsewhere. An
    error for a Safari target with another ball, or a Safari Ball elsewhere. *)
