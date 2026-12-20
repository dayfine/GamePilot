(** The way from wherever a save stands to a checkpoint's declared start, one
    move at a time: a walk when one reaches it; else leave the building, Fly
    within the region, and take the Seagallop between Kanto and the Sevii
    Islands. Pure: the caller reads the player and moves them ({!Start_travel}).

    Not in the fork, whose checkpoints start where the previous one ended; an
    unattended dex queue (issue 1852) starts each plan after any other. Navel
    Rock and Birth Island are not reached: a start or save there is an error. *)

(** One move toward the start. *)
type move =
  | Walk_to of Pokemon_engine.Pose.grid
      (** Walk to the pose: the start itself, or a Seagallop sailor. *)
  | Walk_outdoors  (** Leave the building for the nearest Fly-able tile. *)
  | Fly of Fly_towns.town  (** Fly to the town, in the player's region. *)
  | Sail of string
      (** The Seagallop to that place (["VermilionCity"], ["FourIsland"]),
          facing the sailor. *)

type where = {
  at : Pokemon_engine.Pose.observed;  (** Where the player is reckoned. *)
  outdoors : bool;  (** Whether Fly works on its map. *)
}
(** Where the save stands, as the next move needs it. *)

val region_of : Fly_towns.t -> string -> string option
(** The fly-map region of a map: a Sevii island's maps (named from its town,
    ["FourIsland_IcefallCave_Entrance"]) and Mt. Ember's are their island's
    region, Navel Rock and Birth Island none, any other map ["kanto"]. *)

val next_move :
  Fly_towns.t ->
  walks:(Pokemon_engine.Pose.observed -> Pokemon_engine.Pose.grid -> bool) ->
  where ->
  Pokemon_engine.Pose.grid ->
  (move, string) result
(** The next move toward the target start. [walks from target]: a walk from
    [from] reaches [target]. Fails when the save's or the target's region is not
    known, or no town of the target's region walks to it. *)

val max_moves : int
(** The most moves one connection takes (out, Fly, walk, Sail, out, Fly, walk):
    a caller stops after this many. *)
