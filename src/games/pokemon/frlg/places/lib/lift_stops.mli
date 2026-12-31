(** FireRed's two lifts (the Celadon Department Store and the Rocket Hideout):
    their panel menus, their floor exits, and the ride a walk to a place on
    another floor takes ({!Checkpoints_expand.Place_routes.game}'s [ride]). *)

(** One of FireRed's two lifts: [Rocket_hideout] (B1F, B2F, B4F) or [Dept_store]
    (5F down to 1F). *)
type lift = Rocket_hideout | Dept_store

type stop = {
  lift : lift;
  floor : string;  (** As the lift's panel names it: ["4F"]. *)
  map : string;
  door : Checkpoints_expand.Place_routes.spot;
      (** Below the floor's lift door, facing it: where a ride starts. *)
  exit : Checkpoints_expand.Place_routes.spot;
      (** Where a ride to this floor lets the player out (the same tile, facing
          south). *)
}
(** One floor a lift stops at. *)

val stops : lift -> stop list
(** The lift's floors in panel order, top first (excluding EXIT). *)

val menu : lift -> string list
(** Panel menu rows, top first, ending with ["EXIT"]. *)

val exits : lift -> Pokemon_engine.Pose.grid list
(** Floor exits, top first: a tile south of each lift door, facing south. *)

val of_map : string -> stop option
(** The lift stop on that map, if a lift stops there. *)

val way_out : lift -> stop
(** The floor a walk to anywhere off the lift's floors leaves from: the store's
    1F, the hideout's B1F (its stairs up to the Game Corner). *)

val ride :
  at:Checkpoints_expand.Place_routes.spot ->
  Checkpoints_expand.Place_routes.spot ->
  (Checkpoints_expand.Place_routes.ride option, string) result
(** The lift ride a walk from [at] to the spot takes: between their floors when
    both are on one lift, down to {!way_out} when leaving the lift's floors, up
    from it when arriving; none when the floors are the same or neither is on a
    lift. A walk between two lifts is an error. *)
