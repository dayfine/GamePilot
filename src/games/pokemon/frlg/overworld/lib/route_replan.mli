(** Replans the remaining legs of a FireRed walk when a sign speaks at every
    hold ({!Before_signs}) or a trainer battle stops a leg. *)

open Grid_maps
open Grid_geometry

type leg = Connected_maps.place Grid_planning.Leg.t
(** One planned leg on the connected maps. *)

val rejoin :
  log:(string -> unit) ->
  Frlg_steps.world ->
  before:leg option ->
  leg ->
  leg list ->
  (Connected_maps.place * leg list, Pokemon_engine.Failure.cause) result
(** Finds the unique sign stop ahead of [leg] ({!Before_signs}) and replans
    [legs] from there. Fails as [leg_blocked] when no sign, more than one sign,
    or no path from the sign is found. *)

val past_trainer :
  Frlg_steps.world ->
  Connected_maps.place ->
  facing:Direction.t ->
  leg list ->
  (leg list, Pokemon_engine.Failure.cause) result
(** Replans from [place] facing [facing] past a trainer who stopped the first
    leg of [legs]: joins that leg's end first so the remaining authored legs
    stay intact, or else the route's end. Fails as [trainer_in_the_way] when
    neither is reachable. *)
