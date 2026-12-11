open Sv_rules.Walk_args
module F = Json_field
module Route_decode = Engine_plan_format.Waypoint_route_decode

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let num_of_json = function
  | `Float f -> Some f
  | `Int n -> Some (float_of_int n)
  | _ -> None

let to_walk_waypoint (w : Stick_walk.Map_leg.waypoint) (confirm, steady) :
    waypoint =
  {
    name = w.name;
    pin = { x = w.pin.x; y = w.pin.y };
    stop_radius = w.stop_radius;
    confirm;
    steady;
  }

(* SV's own waypoint fields: ["confirm": true] marks a high-risk waypoint,
   ["steady": true] one whose leg a ride rides steadily (a narrow ridge). *)
let confirm_field = "confirm"
let steady_field = "steady"

let flags ~where args =
  F.records ~where "route" args (fun ~where w ->
      let* confirm = F.bool_or ~where ~default:false confirm_field w in
      let+ steady = F.bool_or ~where ~default:false steady_field w in
      (confirm, steady))

(* The walk marks confirm waypoints by name (Sv_walk.Plan_route), so a route with a
   confirm waypoint names each waypoint once. *)
let unique_names ~where (waypoints : waypoint list) =
  let names = List.map (fun (w : waypoint) -> w.name) waypoints in
  let confirmed = List.exists (fun (w : waypoint) -> w.confirm) waypoints in
  match
    List.find_opt
      (fun n -> List.length (List.filter (String.equal n) names) > 1)
      names
  with
  | Some n when confirmed ->
      F.error
        "%sroute names %s twice; a route with a confirm waypoint names each \
         waypoint once."
        where n
  | _ -> Ok waypoints

let start_opt ~where args =
  match List.assoc_opt "start" args with
  | None -> Ok None
  | Some (`List [ a; b ]) -> (
      match (num_of_json a, num_of_json b) with
      | Some x, Some y -> Ok (Some { x; y })
      | _ -> F.error "%sstart must be [x, y] numbers." where)
  | Some _ -> F.error "%sstart must be [x, y] numbers." where

(* A ride's [dash_from_px]: a positive number of minimap px. *)
let dash_from_px ~where args =
  match List.assoc_opt "dash_from_px" args with
  | None -> Ok None
  | Some json -> (
      match num_of_json json with
      | Some px when Float.is_finite px && px > 0. -> Ok (Some px)
      | _ -> F.error "%sdash_from_px must be a positive number." where)

let route_path ~where args =
  let* map = F.string ~where "map" args in
  if String.trim map = "" then F.error "%smap must not be empty." where
  else
    (* [by] is the walk's travel ({!travel}), not the engine's move method. *)
    let* start = start_opt ~where args in
    let* dash_from_px = dash_from_px ~where args in
    let* { waypoints; _ } =
      Route_decode.route
        ~game_fields:[ confirm_field; steady_field ]
        ~where
        (List.filter
           (fun (k, _) -> not (List.mem k [ "start"; "by"; "dash_from_px" ]))
           args)
    in
    let* flags = flags ~where args in
    let+ waypoints =
      unique_names ~where (List.map2 to_walk_waypoint waypoints flags)
    in
    Route { map; start; waypoints; dash_from_px }

(* A steady waypoint slows a ride (Sv_walk.Steady_ride): on foot is slow
   already, and a dash is the opposite of steady. *)
let has_steady = function
  | Route { waypoints; _ } ->
      List.exists (fun (w : waypoint) -> w.steady) waypoints
  | Legs _ | Sticks _ | Timed_sticks _ -> false

let check_steady ~where ~by path =
  match by with
  | Ride -> Ok ()
  | (On_foot | Ride_dash) when has_steady path ->
      F.error "%s\"steady\" waypoints belong with by \"ride\"." where
  | On_foot | Ride_dash -> Ok ()
