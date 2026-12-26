type leg = Engine_rules.Stick_leg.t = { angle_deg : float; walk_ms : int }

type stick_move = {
  x : float;
  y : float;
  right_stick : float * float;
  hold_ms : int;
  jump : bool;
  dash : bool;
}

type point = { x : float; y : float }

type waypoint = {
  name : string;
  pin : point;
  stop_radius : float;
  confirm : bool;
  steady : bool;
  aim : bool;
}

type travel = On_foot | Ride | Ride_dash
type ability = Dash | Swim | High_jump | Glide | Climb

type route = {
  map : string;
  start : point option;
  waypoints : waypoint list;
  dash_from_px : float option;
  start_unread : bool;
  ride_speed : float option;
}

type path =
  | Legs of leg list
  | Route of route
  | Sticks of stick_move list
  | Timed_sticks of stick_move list
  | Way_from of { route : string }

type mode = Directional | Directional_spam_a

type until =
  | Dialog of mode
  | Dialog_race of { mode : mode; stick : float * float }
  | Dialog_if_any
  | Enter_door
  | Area_change
  | Talk_probe
  | Battle
  | Orthworm_in_sight
  | Gym_icon_door of { aim_offset_px : float * float }
  | Titan_battle
  | Objective_marker_shown
  | Objective_marker_near

type wild = Fight of int option | Flee | Flee_and_go | Abort
type stay_centred = { max_ratio : float }
type corridor_surface = Grass | Rock_trail | Cave_stone

type t = {
  by : travel;
  recenter : bool;
  path : path;
  until : until option;
  wild : wild;
  stay_centred : stay_centred option;
  steer : bool;
  dodge_pokemon : bool;
  follow : Camera_aim.landmark option;
  arrive_x_px : int option;
  lanes : bool;
  rim : float;
  no_dialog : bool;
  keyframe : Keyframe_gate.t option;
  keyframe_steer : Keyframe_steer.t option;
  corridor : corridor_surface option;
}

let default =
  {
    by = On_foot;
    recenter = false;
    path = Legs [];
    until = None;
    wild = Fight None;
    stay_centred = None;
    steer = false;
    dodge_pokemon = false;
    follow = None;
    arrive_x_px = None;
    lanes = false;
    rim = 0.;
    no_dialog = false;
    keyframe = None;
    keyframe_steer = None;
    corridor = None;
  }

let travel_name = function
  | On_foot -> "on_foot"
  | Ride -> "ride"
  | Ride_dash -> "dash"

let travel_of_name name =
  List.find_opt (fun t -> travel_name t = name) [ On_foot; Ride; Ride_dash ]

let mounted = function On_foot -> false | Ride | Ride_dash -> true
let travel_ability = function On_foot | Ride -> None | Ride_dash -> Some Dash

let walk_ability { by; path; _ } =
  match (travel_ability by, path) with
  | Some a, _ -> Some a
  | None, Route { dash_from_px = Some _; _ } -> Some Dash
  | None, _ -> None

let ability_name = function
  | Dash -> "dash"
  | Swim -> "swim"
  | High_jump -> "high_jump"
  | Glide -> "glide"
  | Climb -> "climb"

let ability_of_name name =
  List.find_opt
    (fun a -> ability_name a = name)
    [ Dash; Swim; High_jump; Glide; Climb ]

let stick_of_direction = function
  | "forward" -> Some (0., 1.)
  | "back" -> Some (0., -1.)
  | "left" -> Some (-1., 0.)
  | "right" -> Some (1., 0.)
  | _ -> None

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
  | Some Dialog_if_any -> [ "until dialog_if_any" ]
  | Some Enter_door -> [ "until enter_door" ]
  | Some Area_change -> [ "until area_change" ]
  | Some Talk_probe -> [ "until talk_probe" ]
  | Some Battle -> [ "until battle" ]
  | Some Orthworm_in_sight -> [ "until orthworm_in_sight" ]
  | Some Titan_battle -> [ "until titan_battle" ]
  | Some Objective_marker_shown -> [ "until objective_marker_shown" ]
  | Some Objective_marker_near -> [ "until objective_marker_near" ]
  | Some (Gym_icon_door { aim_offset_px = 0., 0. }) -> [ "until gym_icon_door" ]
  | Some (Gym_icon_door { aim_offset_px = x, y }) ->
      [ Printf.sprintf "until gym_icon_door(%g,%g)" x y ]

let waypoint_text (w : waypoint) =
  Printf.sprintf "%s(%.0f,%.0f)%s%s%s" w.name w.pin.x w.pin.y
    (if w.confirm then " confirm" else "")
    (if w.steady then " steady" else "")
    (if w.aim then " aim" else "")

let start_text (p : point) = Printf.sprintf "start(%.0f,%.0f)" p.x p.y
let dash_from_text px = Printf.sprintf "dash_from(%.0f)" px
let ride_speed_text px = Printf.sprintf "ride_speed(%.1f)" px

let right_stick_text = function
  | 0., 0. -> ""
  | rx, ry -> Printf.sprintf ",right(%.1f,%.1f)" rx ry

let stick_text ({ x; y; right_stick; hold_ms; jump; dash } : stick_move) =
  Printf.sprintf "stick(%.1f,%.1f%s,%dms%s%s)" x y
    (right_stick_text right_stick)
    hold_ms
    (if jump then ", jump" else "")
    (if dash then ", dash" else "")

let path_words = function
  | Legs legs -> List.map Engine_rules.Stick_leg.to_string legs
  | Route { map; start; waypoints; dash_from_px; ride_speed; _ } ->
      Printf.sprintf "route(%s)" map
      :: (Option.to_list (Option.map start_text start)
         @ List.map waypoint_text waypoints
         @ Option.to_list (Option.map dash_from_text dash_from_px)
         @ Option.to_list (Option.map ride_speed_text ride_speed))
  | Sticks moves -> List.map stick_text moves
  | Timed_sticks moves -> "timed" :: List.map stick_text moves
  | Way_from { route } -> [ Printf.sprintf "way_from(%s)" route ]

let travel_words = function
  | On_foot -> []
  | (Ride | Ride_dash) as by -> [ "by " ^ travel_name by ]

let recenter_words recenter = if recenter then [ "recenter" ] else []

let wild_words = function
  | Fight None -> []
  | Fight (Some slot) -> [ Printf.sprintf "wild_move %d" slot ]
  | Flee -> [ "wild flee" ]
  | Flee_and_go -> [ "wild flee_and_go" ]
  | Abort -> [ "wild abort" ]

let stay_centred_words = function
  | Some { max_ratio } -> [ Printf.sprintf "stay_centred %g" max_ratio ]
  | None -> []

let steer_words = function
  | Some (k : Keyframe_steer.t) ->
      let image (w : Keyframe_steer.waypoint) = w.image in
      [ "keyframe_steer " ^ String.concat "," (List.map image k.waypoints) ]
  | None -> []

let to_string
    {
      by;
      recenter;
      path;
      until;
      wild;
      stay_centred;
      steer;
      dodge_pokemon = _;
      follow = _;
      arrive_x_px = _;
      lanes = _;
      rim = _;
      no_dialog;
      keyframe;
      keyframe_steer;
      corridor = _;
    } =
  String.concat " "
    (("walk" :: travel_words by)
    @ recenter_words recenter @ path_words path @ until_words until
    @ wild_words wild
    @ stay_centred_words stay_centred
    @ (if steer then [ "steer" ] else [])
    @ (if no_dialog then [ "no_dialog" ] else [])
    @ Option.fold ~none:[]
        ~some:(fun k -> [ Keyframe_gate.to_string k ])
        keyframe
    @ steer_words keyframe_steer)
