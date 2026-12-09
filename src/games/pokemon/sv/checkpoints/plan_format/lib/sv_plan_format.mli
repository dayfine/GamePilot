(** How SV's plans write {!Sv_rules}: zones
    ({!Engine_plan_format.Zone_pose_decode}), SV's own event kinds ([walk] with
    {!Walk_decode}'s args, [fly] between places of
    [Sv_fly_places.Fly_place_table], [trainer_battle], [titan_battle],
    [star_barrage], [remember_moves] and [lead_with] with
    {!Remember_moves_decode}'s args, [mart] with {!Mart_decode}'s, ...; each
    one's args and defaults in its decoder), any event's per-game args
    ({!By_game_decode}), and empty postconditions. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Sv_rules
