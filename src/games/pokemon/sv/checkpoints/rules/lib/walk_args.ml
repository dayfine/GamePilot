type leg = Engine_rules.Stick_leg.t = { angle_deg : float; walk_ms : int }
type stick_move = { x : float; y : float; hold_ms : int }
type point = { x : float; y : float }
type waypoint = { name : string; pin : point; stop_radius : float }
type move_method = Walk | Run | Ride | Ride_dash | Glide | Fly
type route = { map : string; by : move_method; waypoints : waypoint list }
type path = Legs of leg list | Route of route | Sticks of stick_move list
type mode = Directional | Directional_spam_a

type until =
  | Dialog of mode
  | Dialog_race of { mode : mode; stick : float * float }
  | Enter_door

type t = { path : path; until : until option }

let mode_name = function
  | Directional -> "directional"
  | Directional_spam_a -> "directional_spam_a"

let mode_of_name name =
  List.find_opt
    (fun mode -> mode_name mode = name)
    [ Directional; Directional_spam_a ]

let until_words = function
  | None -> []
  | Some (Dialog mode) -> [ "until dialog"; mode_name mode ]
  | Some (Dialog_race { mode; stick = x, y }) ->
      [ Printf.sprintf "until dialog_race(%.1f,%.1f)" x y; mode_name mode ]
  | Some Enter_door -> [ "until enter_door" ]

let method_name = function
  | Walk -> "walk"
  | Run -> "run"
  | Ride -> "ride"
  | Ride_dash -> "ride_dash"
  | Glide -> "glide"
  | Fly -> "fly"

let waypoint_text (w : waypoint) =
  Printf.sprintf "%s(%.0f,%.0f)" w.name w.pin.x w.pin.y

let stick_text ({ x; y; hold_ms } : stick_move) =
  Printf.sprintf "stick(%.1f,%.1f,%dms)" x y hold_ms

let path_words = function
  | Legs legs -> List.map Engine_rules.Stick_leg.to_string legs
  | Route { map; by; waypoints } ->
      Printf.sprintf "route(%s,%s)" map (method_name by)
      :: List.map waypoint_text waypoints
  | Sticks moves -> List.map stick_text moves

let to_string { path; until } =
  String.concat " " (("walk" :: path_words path) @ until_words until)
