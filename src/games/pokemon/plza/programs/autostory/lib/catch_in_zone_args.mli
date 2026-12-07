(** The args of the plan's [catch_in_zone]: [fourth_species] and
    [fifth_species], each the route to that catch's spot as a waypoint route
    ({!Engine_plan_format.Waypoint_route_decode}). Either may be left out; a
    catch the party calls for that the plan does not give fails
    [chain_off_start] (a reload tries again). Only ["walk"] is accepted: PLZA's
    run speed on the map is not measured (docs/design/Waypoint-Movement.md). *)

val of_args : Json_field.obj -> (Plza_story.Zone_catch.routes, string) result
(** The routes; [Error] names the first bad key or field. *)
