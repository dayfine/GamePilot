(** The args of the plan's [catch_in_zone] (03.10, 03.11): the route to each
    catch's spot, as plans write a waypoint route
    ({!Engine_plan_format.Waypoint_route_decode}):

    {v
    "args": {
      "fourth_species": {
        "by": "walk",
        "route": [{"name": "the road entry", "to": [456, 231]}, ...]
      }
    }
    v}

    Each of [fourth_species] and [fifth_species] may be left out; the catch
    fails [chain_off_start] (a reload tries again) when the party calls for one
    the plan does not give. PLZA walks a route by ["walk"] alone: its run's map
    speed is not measured (docs/design/Waypoint-Movement.md), so ["run"] and the
    other methods are refused. *)

val of_args : Json_field.obj -> (Plza_story.Zone_catch.routes, string) result
(** The routes; [Error] names the first bad key or field. *)
