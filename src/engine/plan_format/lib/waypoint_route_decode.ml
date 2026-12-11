module F = Json_field
module Map_leg = Stick_walk.Map_leg
module Move_method = Stick_walk.Move_method

type t = { by : Move_method.t; waypoints : Map_leg.waypoint list }

let ( let* ) = F.( let* )

let move_method_of_name = function
  | "walk" -> Some Move_method.Walk
  | "run" -> Some Run
  | "ride" -> Some Ride
  | "ride_dash" -> Some Ride_dash
  | "glide" -> Some Glide
  | "fly" -> Some Fly
  | _ -> None

let by ~where args =
  let* name = F.string_opt ~where "by" args in
  match Option.map move_method_of_name name with
  | None -> Ok Move_method.Walk
  | Some (Some m) -> Ok m
  | Some None ->
      F.error
        "%sby must be \"walk\", \"run\", \"ride\", \"ride_dash\", \"glide\" or \
         \"fly\"."
        where

let number = function
  | `Int n -> Some (float_of_int n)
  | `Float f -> Some f
  | _ -> None

let point ~where w =
  let* at = F.field ~where "to" w in
  match at with
  | `List [ x; y ] -> (
      match (number x, number y) with
      | Some x, Some y -> Ok { Map_leg.x; y }
      | _ -> F.error "%sto is not [x, y], two numbers." where)
  | _ -> F.error "%sto is not [x, y], two numbers." where

let radius ~where w =
  match F.find "radius" w with
  | None -> Ok 0.
  | Some v -> (
      match number v with
      | Some r when r >= 0. -> Ok r
      | _ -> F.error "%sradius is not a number of map units, 0 or more." where)

let known_fields = [ "name"; "to"; "radius" ]

let only_known ~game_fields ~where w =
  let fields = known_fields @ game_fields in
  match List.find_opt (fun (k, _) -> not (List.mem k fields)) w with
  | None -> Ok ()
  | Some (k, _) ->
      F.error "%s%s is not a waypoint field (%s)." where k
        (String.concat ", " fields)

let waypoint ~game_fields ~where w : (Map_leg.waypoint, string) result =
  let* () = only_known ~game_fields ~where w in
  let* name = F.string ~where "name" w in
  let* pin = point ~where w in
  let* stop_radius = radius ~where w in
  Ok { Map_leg.name; pin; stop_radius }

let waypoints ~game_fields ~where args =
  let* rows = F.field ~where "route" args in
  match rows with
  | `List [] -> F.error "%sroute has no waypoints." where
  | `List _ -> F.records ~where "route" args (waypoint ~game_fields)
  | _ -> F.error "%sroute is not a list of waypoints." where

let route ?(game_fields = []) ~where args =
  let* waypoints = waypoints ~game_fields ~where args in
  let* by = by ~where args in
  Ok { by; waypoints }
