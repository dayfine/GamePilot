(** How SV's plans write {!Sv_rules}: zones
    ({!Engine_plan_format.Zone_pose_decode}), SV's own event kinds
    ([opening_movie], [walk] with {!Walk_decode}'s args, [mash_until_overworld]
    with optional [button] (default ["A"]), [b_after_a] (default false) and
    [stop_on_overworld] (default false), [open_menu], [fly] with [from] and [to]
    places of [Sv_fly_places.Fly_place_table] and optional [zoom] (["keep"], the
    default, ["in"] or ["out"]); an unknown place, or two places with no
    measured way between them, is an error), [titan_battle] with optional
    [phases] (default 1, at least 1), [end] (["dialog"], the default, or
    ["overworld"]), [double_phases] and [unlocks] (ability names, as
    [Walk_args.ability_name] writes them), [fly_to_overlapping_flypoint] with no
    args (fly to the flypoint the player stands at, as the fork's walks that end
    at a Pokémon Center prove their end), [remember_moves] with
    {!Remember_moves_decode}'s args, and empty postconditions. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Sv_rules
