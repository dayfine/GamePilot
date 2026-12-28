open Sv_rules.Walk_args
module F = Json_field
module Route_decode = Engine_plan_format.Waypoint_route_decode

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let num_of_json = function
  | `Float f -> Some f
  | `Int n -> Some (float_of_int n)
  | _ -> None

(* A waypoint's SV-only fields, as the plan gives them. *)
type flags = { confirm : bool; steady : bool; aim : bool }

let to_walk_waypoint (w : Stick_walk.Map_leg.waypoint)
    ({ confirm; steady; aim } : flags) : waypoint =
  {
    name = w.name;
    pin = { x = w.pin.x; y = w.pin.y };
    stop_radius = w.stop_radius;
    confirm;
    steady;
    aim;
  }

(* SV's own waypoint fields: ["confirm": true] marks a high-risk waypoint,
   ["steady": true] one whose leg a ride rides steadily (a narrow ridge),
   ["aim": true] one a ride reaches in one straight hold, uncorrected. *)
let confirm_field = "confirm"
let steady_field = "steady"
let aim_field = "aim"

let flags ~where args =
  F.records ~where "route" args (fun ~where w ->
      let* confirm = F.bool_or ~where ~default:false confirm_field w in
      let* steady = F.bool_or ~where ~default:false steady_field w in
      let+ aim = F.bool_or ~where ~default:false aim_field w in
      { confirm; steady; aim })

(* The walk marks confirm and aim waypoints by name (Sv_walk.Plan_route), so
   a route with either names each waypoint once. *)
let unique_names ~where (waypoints : waypoint list) =
  let names = List.map (fun (w : waypoint) -> w.name) waypoints in
  let confirmed =
    List.exists (fun (w : waypoint) -> w.confirm || w.aim) waypoints
  in
  match
    List.find_opt
      (fun n -> List.length (List.filter (String.equal n) names) > 1)
      names
  with
  | Some n when confirmed ->
      F.error
        "%sroute names %s twice; a route with a confirm or aim waypoint names \
         each waypoint once."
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

(* [start_unread]: a boolean, only beside a start. *)
let start_unread ~where ~start args =
  match (List.assoc_opt "start_unread" args, start) with
  | None, _ -> Ok false
  | Some (`Bool b), Some _ -> Ok b
  | Some (`Bool _), None -> F.error "%sstart_unread needs a start." where
  | Some _, _ -> F.error "%sstart_unread must be true or false." where

(* A ride's [dash_from_px]: a positive number of minimap px. *)
let dash_from_px ~where args =
  match List.assoc_opt "dash_from_px" args with
  | None -> Ok None
  | Some json -> (
      match num_of_json json with
      | Some px when Float.is_finite px && px > 0. -> Ok (Some px)
      | _ -> F.error "%sdash_from_px must be a positive number." where)

(* A ride's [ride_speed]: a positive number of minimap px per second. *)
let ride_speed ~where args =
  match List.assoc_opt "ride_speed" args with
  | None -> Ok None
  | Some json -> (
      match num_of_json json with
      | Some px when Float.is_finite px && px > 0. -> Ok (Some px)
      | _ -> F.error "%sride_speed must be a positive number." where)

(* The walk's own fields beside the route's, not the shared route decoder's. *)
let walk_fields =
  [ "start"; "start_unread"; "by"; "dash_from_px"; "ride_speed" ]

(* A [route] written as its shape (Route_offsets_decode): its points in place
   of the object, read from there on as an inline list is. *)
let inline_route ~where args =
  match List.assoc_opt "route" args with
  | Some (`Assoc route) ->
      let* waypoints =
        Route_offsets_decode.waypoints ~where:(where ^ "route.") route
      in
      Ok
        (List.map
           (fun (k, v) -> if k = "route" then (k, waypoints) else (k, v))
           args)
  | _ -> Ok args

let route_path ~where args =
  let* args = inline_route ~where args in
  let* map = F.string ~where "map" args in
  if String.trim map = "" then F.error "%smap must not be empty." where
  else
    (* [by] is the walk's travel ({!travel}), not the engine's move method. *)
    let* start = start_opt ~where args in
    let* dash_from_px = dash_from_px ~where args in
    let* start_unread = start_unread ~where ~start args in
    let* ride_speed = ride_speed ~where args in
    let* { waypoints; _ } =
      Route_decode.route
        ~game_fields:[ confirm_field; steady_field; aim_field ]
        ~where
        (List.filter (fun (k, _) -> not (List.mem k walk_fields)) args)
    in
    let* flags = flags ~where args in
    let+ waypoints =
      unique_names ~where (List.map2 to_walk_waypoint waypoints flags)
    in
    Route { map; start; waypoints; dash_from_px; start_unread; ride_speed }

(* A steady waypoint slows a ride (Sv_walk.Steady_ride): on foot is slow
   already, and a dash is the opposite of steady. *)
let has_steady = function
  | Route { waypoints; _ } ->
      List.exists (fun (w : waypoint) -> w.steady) waypoints
  | Legs _ | Sticks _ | Timed_sticks _ | Named_route _ -> false

let check_steady ~where ~by path =
  match by with
  | Ride -> Ok ()
  | (On_foot | Ride_dash) when has_steady path ->
      F.error "%s\"steady\" waypoints belong with by \"ride\"." where
  | On_foot | Ride_dash -> Ok ()

(* An aim hold is timed at the ride's speed: on foot and dashing go at
   others. *)
let check_aim ~where ~by = function
  | Route { waypoints; _ }
    when by <> Ride && List.exists (fun (w : waypoint) -> w.aim) waypoints ->
      F.error "%s\"aim\" waypoints belong with by \"ride\"." where
  | Route _ | Legs _ | Sticks _ | Timed_sticks _ | Named_route _ -> Ok ()

let is_route = function
  | Route _ -> true
  | Legs _ | Sticks _ | Timed_sticks _ | Named_route _ -> false

(* A dash already dashes every move; on foot there is no ride to dash. *)
let check_dash_from ~where args ~by path =
  match by with
  | _ when not (List.mem_assoc "dash_from_px" args) -> Ok ()
  | On_foot | Ride_dash ->
      F.error "%s\"dash_from_px\" belongs with by \"ride\"." where
  | Ride when not (is_route path) ->
      F.error "%s\"dash_from_px\" needs a \"route\"." where
  | Ride -> Ok ()

(* On foot there is no mount whose speed to state, and a dash goes at its
   own speed, as a [dash_from_px] move does; only a route sizes holds from
   distances. *)
let check_ride_speed ~where args ~by path =
  match by with
  | _ when not (List.mem_assoc "ride_speed" args) -> Ok ()
  | On_foot | Ride_dash ->
      F.error "%s\"ride_speed\" belongs with by \"ride\"." where
  | Ride when not (is_route path) ->
      F.error "%s\"ride_speed\" needs a \"route\"." where
  | Ride when List.mem_assoc "dash_from_px" args ->
      F.error "%sgive only one of \"ride_speed\" and \"dash_from_px\"." where
  | Ride -> Ok ()

let check_ride ~where args ~by path =
  let* () = check_dash_from ~where args ~by path in
  check_ride_speed ~where args ~by path
