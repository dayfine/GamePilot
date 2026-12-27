(** Where a walk is on an area's plane ({!Sv_rules.Goal_route}). *)

type pose = Sv_rules.Goal_route.pose = { x : float; y : float; heading : float }
(** The walk's place on the plane and its camera's heading. *)
