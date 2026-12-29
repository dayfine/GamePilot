(** How SV's plans write {!Sv_rules}: zones
    ({!Engine_plan_format.Zone_pose_decode}), SV's own event kinds ([walk] with
    {!Walk_decode}'s args, [mash_until_overworld], [open_menu], [fly] between
    places of [Sv_fly_places.Fly_place_table], [titan_battle], [trainer_battle],
    [star_barrage], [fly_to_overlapping_flypoint], [remember_moves], [lead_with]
    and [party_check] with {!Remember_moves_decode}'s args, [mart] from
    [Sv_mart_stock.Mart_stock]'s stock, ...; each one's args and defaults in its
    decoder), and empty postconditions. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Sv_rules

module Described_route_decode = Described_route_decode
(** {!Described_route_decode}: a route's walk as described, from its file. *)

module Goal_route_decode = Goal_route_decode
(** {!Goal_route_decode}: a route and its ground, from their files. *)

module Route_legs_decode = Route_legs_decode
(** {!Route_legs_decode}: the file of a walk its legs steer. *)
