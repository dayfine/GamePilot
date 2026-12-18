(* Sv_plan_format: SV's own event kinds read from a plan's args (a walk's legs
   or waypoint route, end and mode; the mash's b_after_a; open_menu), the errors
   for malformed args, and 01.06's plan file decoded into its events. No fakes:
   the args are JSON literals and the plan is the program's own file. *)

open OUnit2
open Matchers

(* Re-declared so [ppx_deriving] prints them and [ppx_test_matcher] derives
   [match_walk]. *)
type leg = Engine_rules.Stick_leg.t = { angle_deg : float; walk_ms : int }
[@@deriving show]

type point = Sv_rules.Walk_args.point = { x : float; y : float }
[@@deriving show]

type waypoint = Sv_rules.Walk_args.waypoint = {
  name : string;
  pin : point;
  stop_radius : float;
  confirm : bool;
  steady : bool;
  aim : bool;
}
[@@deriving show]

type travel = Sv_rules.Walk_args.travel = On_foot | Ride | Ride_dash
[@@deriving show]

type ability = Sv_rules.Walk_args.ability =
  | Dash
  | Swim
  | High_jump
  | Glide
  | Climb
[@@deriving show]

type route = Sv_rules.Walk_args.route = {
  map : string;
  start : point option;
  waypoints : waypoint list;
  dash_from_px : float option;
  start_unread : bool;
  ride_speed : float option;
}
[@@deriving show]

type stick_move = Sv_rules.Walk_args.stick_move = {
  x : float;
  y : float;
  right_stick : float * float;
  hold_ms : int;
  jump : bool;
  dash : bool;
}
[@@deriving show]

type path = Sv_rules.Walk_args.path =
  | Legs of leg list
  | Route of route
  | Sticks of stick_move list
  | Timed_sticks of stick_move list
[@@deriving show]

type mode = Sv_rules.Walk_args.mode = Directional | Directional_spam_a
[@@deriving show]

type until = Sv_rules.Walk_args.until =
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
[@@deriving show]

type wild = Sv_rules.Walk_args.wild =
  | Fight of int option
  | Flee
  | Flee_and_go
  | Abort
[@@deriving show]

type stay_centred = Sv_rules.Walk_args.stay_centred = { max_ratio : float }
[@@deriving show]

type landmark_box = Camera_aim.box = { x : int; y : int; w : int; h : int }
[@@deriving show]

type landmark_matcher = Camera_aim.matcher =
  | Colour_mse of { max_score : float }
  | Grey_ncc of { min_score : float; scales : float list }
  | Colour_reader
[@@deriving show]

type landmark = Camera_aim.landmark = {
  template : string;
  area : landmark_box;
  target_x : int;
  tolerance_px : int;
  matcher : landmark_matcher;
}
[@@deriving show]

type keyframe_window = Sv_rules.Keyframe_gate.window = {
  low : float;
  high : float;
}
[@@deriving show]

type keyframe_reference = Sv_rules.Keyframe_gate.reference = {
  image : string;
  min_inliers : int;
  scale : keyframe_window option;
  yaw_deg : keyframe_window option;
}
[@@deriving show]

type keyframe_gate = Sv_rules.Keyframe_gate.t = {
  references : keyframe_reference list;
  frames : int;
}
[@@deriving show]

type keyframe_waypoint = Sv_rules.Keyframe_steer.waypoint = {
  image : string;
  min_inliers : int;
  scale : keyframe_window option;
  from_ms : int;
  until_ms : int;
  heading_deg : float * float;
  tolerance_deg : float;
  hold_until_next : bool;
}
[@@deriving show]

type keyframe_steer = Sv_rules.Keyframe_steer.t = {
  waypoints : keyframe_waypoint list;
  reaim : bool;
}
[@@deriving show]

type goal_point = Sv_rules.Goal_route.point = { x : float; y : float }
[@@deriving show]

type goal_landmark = Sv_rules.Goal_route.landmark = {
  id : string;
  at : goal_point;
  error : float;
  reference : keyframe_reference;
  at_deg : float;
  range_s : float option;
  range_sd : float option;
}
[@@deriving show]

type goal_approach = Sv_rules.Goal_route.approach = {
  look : keyframe_reference list;
  gate : keyframe_gate;
  walk_in_ms : int;
}
[@@deriving show]

type goal_hazard_kind = Sv_rules.Goal_route.hazard_kind = Rock | Drop | Wall
[@@deriving show]

type goal_hazard = Sv_rules.Goal_route.hazard = {
  id : string;
  kind : goal_hazard_kind;
  points : goal_point list;
}
[@@deriving show]

type goal = Sv_rules.Goal_route.t = {
  from : goal_point;
  from_heading : float;
  via : goal_point list;
  goal : goal_point;
  within : float;
  landmarks : goal_landmark list;
  approach : goal_approach option;
  hazards : goal_hazard list;
}
[@@deriving show]

type walk = Sv_rules.Walk_args.t = {
  by : travel;
  recenter : bool;
  path : path;
  until : until option;
  wild : wild;
  stay_centred : stay_centred option;
  steer : bool;
  dodge_pokemon : bool;
  follow : landmark option;
  arrive_x_px : int option;
  lanes : bool;
  rim : float;
  no_dialog : bool;
  keyframe : keyframe_gate option;
  keyframe_steer : keyframe_steer option;
  goal : goal option;
}
[@@deriving test_matcher, show]

type button = Sv_rules.Action.button =
  | A
  | B
  | X
  | Y
  | L
  | R
  | Plus
  | Minus
  | Up
  | Down
  | Left
  | Right
[@@deriving show]

type map_zoom = Sv_rules.Action.map_zoom = Keep_zoom | Zoom_in | Zoom_out
[@@deriving show]

type region = Sv_rules.Fly_route.region = Paldea | Kitakami | Blueberry
[@@deriving show]

type fly_pulse = Sv_rules.Fly_route.pulse = {
  stick : float * float;
  hold_ms : int;
}
[@@deriving show]

type flypoint = Sv_rules.Fly_route.flypoint = Pokecenter | Fast_travel
[@@deriving show]

type fly_route = Sv_rules.Fly_route.t = {
  switch_to : region option;
  east_px : float;
  north_px : float;
  pulses : fly_pulse list;
  snap_to : flypoint;
}
[@@deriving show]

type titan_end = Sv_rules.Action.titan_end = Closing_dialog | Overworld
[@@deriving show]

type barrage_step = Sv_rules.Barrage_step.t =
  | Hold of int
  | Face of float
  | Lets_go
  | Wait of int
[@@deriving show]

type move_type = Sv_rules.Move_type.t =
  | Normal
  | Fire
  | Water
  | Grass
  | Electric
  | Ice
  | Fighting
  | Poison
  | Ground
  | Flying
  | Psychic
  | Bug
  | Rock
  | Ghost
  | Dragon
  | Dark
  | Steel
  | Fairy
[@@deriving show]

type remember_move = Sv_rules.Remember_move.t = {
  row : int option;
  move_type : move_type;
  forget_slot : int option;
}
[@@deriving show]

type heal_trigger = Heal_policy.Heal_rule.trigger =
  | Poisoned
  | Hp_yellow
  | Hp_below
[@@deriving show]

type heal_item_kind = Heal_policy.Heal_rule.item_kind =
  | Hp_restore
  | Poison_cure
[@@deriving show]

type heal_item = Heal_policy.Heal_rule.item =
  | Row of int
  | Kind of heal_item_kind
[@@deriving show]

type heal_rule = Heal_policy.Heal_rule.t = {
  item : heal_item;
  trigger : heal_trigger;
  max_uses : int;
  stock : int option;
  hp_below : int option;
}
[@@deriving show]

type transfer_zone = Sv_rules.Transfer_zone.t = private {
  box : int;
  row : int;
  count : int;
}
[@@deriving show]

type mart_buy = Sv_rules.Mart_order.buy = {
  row : int;
  item : string;
  quantity : int;
  price : int;
}
[@@deriving show]

type mart_order = Sv_rules.Mart_order.t = {
  badges : int;
  budget : int option;
  buys : mart_buy list;
}
[@@deriving show]

type party_slot = Sv_rules.Action.party_slot = {
  slot : int;
  moves : move_type list;
}
[@@deriving show]

type academy_place = Sv_rules.Action.academy_place =
  | Schoolyard
  | Principal_office
[@@deriving show]

type move = Sv_rules.Action.move =
  | Walk of walk
  | Glide of
      (Sv_rules.Glide.t
      [@printer
        fun fmt g -> Format.pp_print_string fmt (Sv_rules.Glide.to_string g)])
  | Dismount
  | Fly of { from : string; to_ : string; zoom : map_zoom; route : fly_route }
  | Fly_to_overlapping_flypoint
  | Align_camera of { landmark : landmark }
  | Seek_camera of { landmark : landmark }
  | Keyframe_pose of { gate : keyframe_gate }
[@@deriving show]

type dialog = Sv_rules.Action.dialog =
  | Press_button of { button : button; count : int; wait_ms : int }
  | Mash_button of { button : button; duration_ms : int; wait_ms : int }
  | Mash_until_overworld of {
      button : button;
      b_after_a : bool;
      stop_on_overworld : bool;
      limit_ms : int;
    }
  | Mash_until_white_triangle of { button : button; limit_ms : int }
  | Mash_until_prompt of { answers : int list; settle_ms : int; limit_ms : int }
  | Talk_refusing_choice of {
      wait_for_talk : bool;
      pass_on_no_talk : bool;
      limit_ms : int;
    }
[@@deriving show]

type battle = Sv_rules.Action.battle =
  | Trainer_battle of {
      heal : heal_rule list;
      partner_heal : heal_rule list;
      terastallize : bool;
      terastallize_every_turn : bool;
      confirm_intro : bool;
      end_on_dialog : bool;
      event_timeout_s : int;
      double : bool;
      moves : int list;
      partner_moves : int list option;
    }
  | Titan_battle of {
      phases : int;
      ends : titan_end;
      double_phases : int list;
      unlocks : ability list;
      moves : int list;
    }
[@@deriving show]

type menu = Sv_rules.Action.menu =
  | Open_menu
  | Ensure_overworld
  | Remember_moves of { member : int; moves : remember_move list }
  | Lead_with of { moves : move_type list }
  | Party_check of { slots : party_slot list }
  | Mart of mart_order
  | Box_deposit of transfer_zone
  | Box_withdraw of transfer_zone
  | Pick_place_in_academy of { place : academy_place; max_presses : int }
[@@deriving show]

type minigame = Sv_rules.Action.minigame =
  | Opening_movie
  | Olive_roll
  | Esp_training
  | Star_barrage of {
      steps : barrage_step list;
      lets_go_wait_ms : int;
      end_wait_ms : int;
    }
[@@deriving show]

type action = Sv_rules.Action.t =
  | Move of move
  | Dialog of dialog
  | Battle of battle
  | Menu of menu
  | Minigame of minigame
[@@deriving show]

let where = "f: checkpoint.events[1].args."

let decode kind args =
  match Sv_plan_format.action_of_plan ~game:"sv" kind with
  | None -> Error (kind ^ " is not an SV event kind")
  | Some read -> (
      match Yojson.Safe.from_string args with
      | `Assoc fields -> read ~where fields
      | _ -> Error "args are not an object")

(* The stick a [[degrees, ms]] leg tilts, as the daemon tilts it. *)
let tilt degrees =
  match Switch.Stick_tilt.toward ~degrees with
  | Ok stick -> (stick :> float * float)
  | Error e -> failwith e

let near_point (x, y) =
  all_of
    [
      field fst (float_equal ~epsilon:1e-6 x);
      field snd (float_equal ~epsilon:1e-6 y);
    ]

let decodes_to kind args expected _ =
  assert_that (decode kind args)
    (is_ok_and_holds (equal_to ~printer:show_action expected))

let refused kind args message _ =
  assert_that (decode kind args)
    (is_error_and_holds (equal_to ~printer:Fun.id (where ^ message)))

(* A route walk's start and whether the plan calls it unread. *)
let start_decodes args ~start ~start_unread _ =
  let stated = function
    | Ok (Move (Walk { path = Route r; _ })) ->
        Ok (Option.map (fun (p : point) -> (p.x, p.y)) r.start, r.start_unread)
    | Ok _ -> Error "not a route walk"
    | Error e -> Error e
  in
  assert_that
    (stated (decode "walk" args))
    (equal_to ~printer:[%show: ((float * float) option * bool, string) result]
       (Ok (start, start_unread)))

(* A route walk's stated ride speed. *)
let ride_speed_decodes args ~ride_speed _ =
  let stated = function
    | Ok (Move (Walk { path = Route r; _ })) -> Ok r.ride_speed
    | Ok _ -> Error "not a route walk"
    | Error e -> Error e
  in
  assert_that
    (stated (decode "walk" args))
    (equal_to ~printer:[%show: (float option, string) result] (Ok ride_speed))

(* A fly's route: its map and the cursor's move in px, which the pulses
   follow (Sv_rules.Fly_route). *)
let fly_measured args ~switch_to ~east_px ~north_px _ =
  let moved = function
    | Ok (Move (Fly { route; _ })) ->
        Ok (route.switch_to, route.east_px, route.north_px)
    | Ok _ -> Error "not a fly"
    | Error e -> Error e
  in
  assert_that
    (moved (decode "fly" args))
    (is_ok_and_holds
       (equal_to
          ~printer:(fun (r, e, n) ->
            Printf.sprintf "%s %.0f %.0f"
              (Option.fold ~none:"same map" ~some:show_region r)
              e n)
          (switch_to, east_px, north_px)))

let walk_of = function Move (Walk walk) -> Some walk | _ -> None

let nemona_walk _ =
  assert_that
    (decode "walk"
       {|{"legs": [[146.86, 3200], [99.3, 4800], [58.05, 0]],
          "end": "dialog", "mode": "directional_spam_a"}|})
    (is_ok_and_holds
       (matching walk_of
          (match_walk
             ~by:(equal_to ~printer:show_travel On_foot)
             ~recenter:(equal_to ~printer:string_of_bool false)
             ~path:
               (equal_to ~printer:show_path
                  (Legs
                     [
                       { angle_deg = 146.86; walk_ms = 3200 };
                       { angle_deg = 99.3; walk_ms = 4800 };
                       { angle_deg = 58.05; walk_ms = 0 };
                     ]))
             ~until:
               (is_some_and
                  (equal_to ~printer:show_until (Dialog Directional_spam_a)))
             ~wild:(equal_to ~printer:show_wild (Fight None))
             ~stay_centred:is_none
             ~steer:(equal_to ~printer:string_of_bool false)
             ~dodge_pokemon:(equal_to ~printer:string_of_bool false)
             ~follow:is_none ~arrive_x_px:is_none
             ~lanes:(equal_to ~printer:string_of_bool false)
             ~rim:(equal_to ~printer:string_of_float 0.)
             ~no_dialog:(equal_to ~printer:string_of_bool false)
             ~keyframe:is_none ~keyframe_steer:is_none ~goal:is_none)))

let goal_of = function
  | Move (Walk { goal = Some g; _ }) -> Some g.hazards
  | _ -> None

let goal_hazards _ =
  assert_that
    (decode "walk"
       {|{"wild": "flee_and_go", "goal": {"plane": "p", "to": [-6, 14],
          "hazards": [{"id": "rim", "kind": "drop", "points": [[2, 1], [2, 13]],
                       "note": "white water below"},
                      {"id": "slab", "kind": "rock",
                       "points": [[-1, 9], [-5, 13], [0, 13]]}]}}|})
    (is_ok_and_holds
       (matching goal_of
          (equal_to ~printer:[%show: goal_hazard list]
             [
               {
                 id = "rim";
                 kind = Drop;
                 points = [ { x = 2.; y = 1. }; { x = 2.; y = 13. } ];
               };
               {
                 id = "slab";
                 kind = Rock;
                 points =
                   [
                     { x = -1.; y = 9. };
                     { x = -5.; y = 13. };
                     { x = 0.; y = 13. };
                   ];
               };
             ])))

(* A 6th element "dash" holds the left stick's click with the move, as the
   hand drives dash; 5 elements stay a plain move. *)
let test_dash_element =
  decodes_to "walk"
    {|{"by": "ride", "timed_sticks": [[0, 1, 0.5, 0, 500, "dash"],
                                       [0, 1, 0, 0, 300]]}|}
    (Move
       (Walk
          {
            Sv_rules.Walk_args.default with
            by = Ride;
            path =
              Timed_sticks
                [
                  {
                    x = 0.;
                    y = 1.;
                    right_stick = (0.5, 0.);
                    hold_ms = 500;
                    jump = false;
                    dash = true;
                  };
                  {
                    x = 0.;
                    y = 1.;
                    right_stick = (0., 0.);
                    hold_ms = 300;
                    jump = false;
                    dash = false;
                  };
                ];
          }))

let stay_centred_cases =
  [
    "legs that stay centred"
    >:: decodes_to "walk"
          {|{"legs": [[90, 500]], "stay_centred": {"max_ratio": 0.6}}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [ { angle_deg = 90.; walk_ms = 500 } ];
                  stay_centred = Some { max_ratio = 0.6 };
                }));
    "stay_centred needs legs"
    >:: refused "walk"
          {|{"route": [{"name": "a", "to": [1, 2]}], "map": "poco_path",
             "stay_centred": {"max_ratio": 0.6}}|}
          "\"stay_centred\" needs \"legs\".";
    "stay_centred is not for an area change"
    >:: refused "walk"
          {|{"legs": [[90, 500]], "end": "area_change",
             "stay_centred": {"max_ratio": 0.6}}|}
          "\"stay_centred\" does not belong with \"end\": \"area_change\".";
    "stay_centred's max_ratio above 0"
    >:: refused "walk"
          {|{"legs": [[90, 500]], "stay_centred": {"max_ratio": 0}}|}
          "stay_centred.max_ratio must be a number above 0.";
  ]

let decode_cases =
  [
    "01.04's walk: decimal headings, the end with A mashed" >:: nemona_walk;
    "a whole-degree heading"
    >:: decodes_to "walk" {|{"legs": [[90, 500]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [ { angle_deg = 90.; walk_ms = 500 } ];
                }));
    "the end with no mode: the stick only"
    >:: decodes_to "walk" {|{"legs": [[242.54, 7000]], "end": "dialog"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [ { angle_deg = 242.54; walk_ms = 7000 } ];
                  until = Some (Dialog Directional);
                }));
    "the mode named"
    >:: decodes_to "walk"
          {|{"legs": [[0, 0]], "end": "dialog", "mode": "directional"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [ { angle_deg = 0.; walk_ms = 0 } ];
                  until = Some (Dialog Directional);
                }));
    "waypoint route with default walk method"
    >:: decodes_to "walk"
          {|{"map": "poco_path",
             "route": [
               {"name": "bend", "to": [415, 290]},
               {"name": "cliff", "to": [470, 260], "radius": 8}
             ],
             "end": "dialog"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path =
                    Route
                      {
                        map = "poco_path";
                        start = None;
                        dash_from_px = None;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "bend";
                              pin = { x = 415.; y = 290. };
                              stop_radius = 0.;
                              confirm = false;
                              steady = false;
                              aim = false;
                            };
                            {
                              name = "cliff";
                              pin = { x = 470.; y = 260. };
                              stop_radius = 8.;
                              confirm = false;
                              steady = false;
                              aim = false;
                            };
                          ];
                      };
                  until = Some (Dialog Directional);
                }));
    "both legs and route refused"
    >:: refused "walk"
          {|{"legs": [[0, 500]], "map": "poco_path",
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "give only one of \"legs\", \"route\", \"sticks\", or \
           \"timed_sticks\".";
    "a confirm waypoint decodes"
    >:: decodes_to "walk"
          {|{"map": "glaseado", "by": "ride",
             "route": [{"name": "ramp_entry", "to": [1545, 743],
                        "confirm": true}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Route
                      {
                        map = "glaseado";
                        start = None;
                        dash_from_px = None;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "ramp_entry";
                              pin = { x = 1545.; y = 743. };
                              stop_radius = 0.;
                              confirm = true;
                              steady = false;
                              aim = false;
                            };
                          ];
                      };
                }));
    "a steady waypoint on a ride decodes"
    >:: decodes_to "walk"
          {|{"map": "south_province_six", "by": "ride",
             "route": [{"name": "neck", "to": [530, 505], "steady": true}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Route
                      {
                        map = "south_province_six";
                        start = None;
                        dash_from_px = None;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "neck";
                              pin = { x = 530.; y = 505. };
                              stop_radius = 0.;
                              confirm = false;
                              steady = true;
                              aim = false;
                            };
                          ];
                      };
                }));
    "an aim waypoint decodes"
    >:: decodes_to "walk"
          {|{"map": "alfornada", "by": "ride",
             "route": [{"name": "ridge_mid", "to": [551, 491], "aim": true,
                        "confirm": true}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Route
                      {
                        map = "alfornada";
                        start = None;
                        start_unread = false;
                        ride_speed = None;
                        dash_from_px = None;
                        waypoints =
                          [
                            {
                              name = "ridge_mid";
                              pin = { x = 551.; y = 491. };
                              stop_radius = 0.;
                              confirm = true;
                              steady = false;
                              aim = true;
                            };
                          ];
                      };
                }));
    "a steady waypoint on foot refused"
    >:: refused "walk"
          {|{"map": "poco_path", "route": [{"name": "a", "to": [1, 2], "steady": true}]}|}
          "\"steady\" waypoints belong with by \"ride\".";
    "a steady waypoint on a dash refused"
    >:: refused "walk"
          {|{"map": "m", "by": "dash",
             "route": [{"name": "a", "to": [1, 2], "steady": true}]}|}
          "\"steady\" waypoints belong with by \"ride\".";
    "an aim waypoint on foot refused"
    >:: refused "walk"
          {|{"map": "poco_path", "route": [{"name": "a", "to": [1, 2], "aim": true}]}|}
          "\"aim\" waypoints belong with by \"ride\".";
    "a repeated name in a route with a confirm waypoint refused"
    >:: refused "walk"
          {|{"map": "poco_path", "route": [{"name": "a", "to": [1, 2], "confirm": true},
                                   {"name": "a", "to": [3, 4]}]}|}
          "route names a twice; a route with a confirm or aim waypoint names \
           each waypoint once.";
    "a waypoint's unknown field refused"
    >:: refused "walk"
          {|{"map": "poco_path", "route": [{"name": "a", "to": [1, 2], "stop": 1}]}|}
          "route[0].stop is not a waypoint field (name, to, radius, confirm, \
           steady, aim).";
    "route without map refused"
    >:: refused "walk" {|{"route": [{"name": "a", "to": [1, 2]}]}|}
          "map is missing.";
    "route with ride method decodes"
    >:: decodes_to "walk"
          {|{"map": "mesagoza_cortondo", "by": "ride",
             "route": [{"name": "west_gate", "to": [1228, 175]}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Route
                      {
                        map = "mesagoza_cortondo";
                        start = None;
                        dash_from_px = None;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "west_gate";
                              pin = { x = 1228.; y = 175. };
                              stop_radius = 0.;
                              confirm = false;
                              steady = false;
                              aim = false;
                            };
                          ];
                      };
                }));
    "a route by dash decodes"
    >:: decodes_to "walk"
          {|{"map": "poco_path", "by": "dash",
             "route": [{"name": "a", "to": [1, 2]}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride_dash;
                  path =
                    Route
                      {
                        map = "poco_path";
                        start = None;
                        dash_from_px = None;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "a";
                              pin = { x = 1.; y = 2. };
                              stop_radius = 0.;
                              confirm = false;
                              steady = false;
                              aim = false;
                            };
                          ];
                      };
                }));
    "a ride's dash_from_px decodes"
    >:: decodes_to "walk"
          {|{"map": "poco_path", "by": "ride", "dash_from_px": 80,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Route
                      {
                        map = "poco_path";
                        start = None;
                        dash_from_px = Some 80.;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "a";
                              pin = { x = 1.; y = 2. };
                              stop_radius = 0.;
                              confirm = false;
                              steady = false;
                              aim = false;
                            };
                          ];
                      };
                }));
    "dash_from_px by dash refused"
    >:: refused "walk"
          {|{"map": "p", "by": "dash", "dash_from_px": 80,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "\"dash_from_px\" belongs with by \"ride\".";
    "dash_from_px on foot refused"
    >:: refused "walk"
          {|{"map": "p", "dash_from_px": 80,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "\"dash_from_px\" belongs with by \"ride\".";
    "dash_from_px on legs refused"
    >:: refused "walk"
          {|{"by": "ride", "dash_from_px": 80, "legs": [[90, 3000]]}|}
          "\"dash_from_px\" needs a \"route\".";
    "a dash_from_px of 0 refused"
    >:: refused "walk"
          {|{"map": "p", "by": "ride", "dash_from_px": 0,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "dash_from_px must be a positive number.";
    "legs by dash decode"
    >:: decodes_to "walk" {|{"by": "dash", "legs": [[90, 3000]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride_dash;
                  path = Legs [ { angle_deg = 90.; walk_ms = 3000 } ];
                }));
    "sticks by dash refused"
    >:: refused "walk" {|{"by": "dash", "sticks": [["forward", 500]]}|}
          "by \"dash\" needs \"legs\" or a \"route\".";
    "a dash into a dialog refused"
    >:: refused "walk" {|{"by": "dash", "legs": [[0, 500]], "end": "dialog"}|}
          "a ride does not end in a dialog: ride to the spot, then walk on \
           foot to the talk.";
    ( "every ability with no movement refused, on any path" >:: fun _ ->
      List.iter
        (fun ability ->
          assert_that
            (decode "walk"
               (Printf.sprintf {|{"by": %S, "legs": [[0, 500]]}|} ability))
            (is_error_and_holds
               (equal_to ~printer:Fun.id
                  (Printf.sprintf
                     "%sby %S: Koraidon's or Miraidon's %s ability has no \
                      movement yet (\"dash\" is the one a walk travels by)."
                     where ability ability))))
        [ "swim"; "high_jump"; "glide"; "climb" ] );
    "a by other than on_foot, ride or dash refused"
    >:: refused "walk" {|{"by": "walk", "legs": [[0, 500]]}|}
          "by must be \"on_foot\" (the default), \"ride\" or \"dash\".";
    "legs by ride: mounts, then to a door"
    >:: decodes_to "walk"
          {|{"by": "ride", "legs": [[0.0, 3000]], "end": "enter_door"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path = Legs [ { angle_deg = 0.; walk_ms = 3000 } ];
                  until = Some Enter_door;
                }));
    "a ride's legs, then an area change"
    >:: decodes_to "walk"
          {|{"by": "ride", "legs": [[0.0, 7500]], "end": "area_change"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path = Legs [ { angle_deg = 0.; walk_ms = 7500 } ];
                  until = Some Area_change;
                }));
    "an area change after a route refused"
    >:: refused "walk"
          {|{"map": "poco_path", "route": [{"name": "a", "to": [1, 2]}], "end": "area_change"}|}
          "\"end\": \"area_change\" needs \"legs\".";
    "legs on foot, then a talk probe"
    >:: decodes_to "walk" {|{"legs": [[225.0, 300]], "end": "talk_probe"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [ { angle_deg = 225.; walk_ms = 300 } ];
                  until = Some Talk_probe;
                }));
    "a ride, then Orthworm in sight"
    >:: decodes_to "walk"
          {|{"by": "ride", "legs": [[10.0, 100]], "end": "orthworm_in_sight"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path = Legs [ { angle_deg = 10.; walk_ms = 100 } ];
                  until = Some Orthworm_in_sight;
                }));
    "Orthworm in sight takes no stick"
    >:: refused "walk"
          {|{"legs": [], "end": "orthworm_in_sight", "stick": [0, 1]}|}
          "mode and stick do not belong with \"end\": \"orthworm_in_sight\".";
    "a ride at a Titan through its talk to its battle"
    >:: decodes_to "walk"
          {|{"by": "ride", "legs": [[90.0, 1000]], "end": "titan_battle"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path = Legs [ { angle_deg = 90.; walk_ms = 1000 } ];
                  until = Some Titan_battle;
                }));
    "a ride that ends where the Titan's marker shows"
    >:: decodes_to "walk"
          {|{"by": "ride", "legs": [[90.0, 1000]], "end": "objective_marker_shown"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path = Legs [ { angle_deg = 90.; walk_ms = 1000 } ];
                  until = Some Objective_marker_shown;
                }));
    "a ride on to the Titan's marker"
    >:: decodes_to "walk"
          {|{"by": "ride", "legs": [[90.0, 1000]], "end": "objective_marker_near"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path = Legs [ { angle_deg = 90.; walk_ms = 1000 } ];
                  until = Some Objective_marker_near;
                }));
    "a objective marker's end takes no mode"
    >:: refused "walk"
          {|{"legs": [], "end": "objective_marker_near", "mode": "directional"}|}
          "mode and stick do not belong with \"end\": \
           \"objective_marker_near\".";
    "a walk on foot into the Gym's doors by its icon"
    >:: decodes_to "walk" {|{"legs": [[287.0, 300]], "end": "gym_icon_door"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [ { angle_deg = 287.; walk_ms = 300 } ];
                  until = Some (Gym_icon_door { aim_offset_px = (0., 0.) });
                }));
    "a walk into the Gym's doors aimed off its icon"
    >:: decodes_to "walk"
          {|{"legs": [], "end": "gym_icon_door", "aim_offset_px": [-9, -7.5]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [];
                  until = Some (Gym_icon_door { aim_offset_px = (-9., -7.5) });
                }));
    "an aim offset needs the Gym icon's door"
    >:: refused "walk"
          {|{"legs": [], "end": "enter_door", "aim_offset_px": [1, 2]}|}
          "aim_offset_px belongs with \"end\": \"gym_icon_door\".";
    "an aim offset is two numbers"
    >:: refused "walk"
          {|{"legs": [], "end": "gym_icon_door", "aim_offset_px": [1]}|}
          "aim_offset_px must be [dx, dy] numbers.";
    "the Gym icon's door takes no mode"
    >:: refused "walk"
          {|{"legs": [], "end": "gym_icon_door", "mode": "directional"}|}
          "mode and stick do not belong with \"end\": \"gym_icon_door\".";
    "a talk probe takes no mode"
    >:: refused "walk"
          {|{"legs": [], "end": "talk_probe", "mode": "directional"}|}
          "mode and stick do not belong with \"end\": \"talk_probe\".";
    "sticks by ride"
    >:: decodes_to "walk" {|{"by": "ride", "sticks": [["forward", 500]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Sticks
                      [
                        {
                          x = 0.;
                          y = 1.;
                          right_stick = (0., 0.);
                          hold_ms = 500;
                          jump = false;
                          dash = false;
                        };
                      ];
                }));
    "by ride, recentered with L first"
    >:: decodes_to "walk"
          {|{"by": "ride", "recenter": true, "legs": [[48.0, 2700]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  recenter = true;
                  path = Legs [ { angle_deg = 48.; walk_ms = 2700 } ];
                }));
    "a recenter that is not a bool refused"
    >:: refused "walk" {|{"recenter": "yes", "legs": [[0, 500]]}|}
          "recenter is not true or false.";
    "a ride's wild battles start on the move named"
    >:: decodes_to "walk"
          {|{"by": "ride", "wild_move": 1, "legs": [[48.0, 2700]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  wild = Fight (Some 1);
                  path = Legs [ { angle_deg = 48.; walk_ms = 2700 } ];
                }));
    "a wild_move past the 4 move slots refused"
    >:: refused "walk" {|{"wild_move": 4, "legs": [[0, 500]]}|}
          "wild_move must be a move slot, 0 to 3.";
    "a wild_move that is not a slot number refused"
    >:: refused "walk" {|{"wild_move": "flamethrower", "legs": [[0, 500]]}|}
          "wild_move must be a move slot, 0 to 3.";
    "a walk that runs from its wild battles"
    >:: decodes_to "walk"
          {|{"by": "ride", "wild": "flee", "legs": [[48.0, 2700]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  wild = Flee;
                  path = Legs [ { angle_deg = 48.; walk_ms = 2700 } ];
                }));
    "a walk that runs from every wild battle and goes on at once"
    >:: decodes_to "walk" {|{"wild": "flee_and_go", "legs": [[48.0, 2700]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  wild = Flee_and_go;
                  path = Legs [ { angle_deg = 48.; walk_ms = 2700 } ];
                }));
    "timed sticks that pass wild Pokémon wide"
    >:: decodes_to "walk"
          {|{"wild": "flee_and_go", "dodge_pokemon": true,
             "timed_sticks": [[0, 1, 2400]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  wild = Flee_and_go;
                  dodge_pokemon = true;
                  path =
                    Timed_sticks
                      [
                        {
                          x = 0.;
                          y = 1.;
                          right_stick = (0., 0.);
                          hold_ms = 2400;
                          jump = false;
                          dash = false;
                        };
                      ];
                }));
    "timed sticks that pick a lane along a ledge's rim, following a landmark"
    >:: decodes_to "walk"
          {|{"wild": "flee_and_go", "lanes": true, "rim": "right",
             "follow": {"template": "lone-tree.png",
                        "area": {"x": 0, "y": 0, "w": 1920, "h": 500},
                        "target_x": 900, "tolerance_px": 40,
                        "match": "ncc", "min_score": 0.6},
             "timed_sticks": [[0, 1, 2400]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  wild = Flee_and_go;
                  lanes = true;
                  rim = 1.;
                  no_dialog = false;
                  follow =
                    Some
                      {
                        template = "lone-tree.png";
                        area = { x = 0; y = 0; w = 1920; h = 500 };
                        target_x = 900;
                        tolerance_px = 40;
                        matcher = Grey_ncc { min_score = 0.6; scales = [ 1. ] };
                      };
                  path =
                    Timed_sticks
                      [
                        {
                          x = 0.;
                          y = 1.;
                          right_stick = (0., 0.);
                          hold_ms = 2400;
                          jump = false;
                          dash = false;
                        };
                      ];
                }));
    "lanes on legs refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "lanes": true, "legs": [[0, 500]]}|}
          "\"lanes\" needs \"timed_sticks\" and \"wild\": \"flee_and_go\".";
    "a rim without lanes refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "rim": "left",
             "timed_sticks": [[0, 1, 2400]]}|}
          "\"rim\" needs \"lanes\": true.";
    "a rim that is no side refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "lanes": true, "rim": "up",
             "timed_sticks": [[0, 1, 2400]]}|}
          "\"rim\" is \"right\" or \"left\".";
    "follow on a walk that would fight refused"
    >:: refused "walk"
          {|{"follow": {"template": "a.png",
                        "area": {"x": 0, "y": 0, "w": 100, "h": 100},
                        "target_x": 10, "tolerance_px": 40},
             "timed_sticks": [[0, 1, 2400]]}|}
          "\"follow\" needs \"timed_sticks\" and \"wild\": \"flee_and_go\".";
    "an arrival with no landmark followed refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "arrive_x_px": 1600,
             "timed_sticks": [[0, 1, 2400]]}|}
          "\"arrive_x_px\" needs \"follow\".";
    "an arrival off the frame refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "arrive_x_px": 2400,
             "follow": {"template": "a.png",
                        "area": {"x": 0, "y": 0, "w": 100, "h": 100},
                        "target_x": 10, "tolerance_px": 40},
             "timed_sticks": [[0, 1, 2400]]}|}
          "\"arrive_x_px\" is between 1 and 1919.";
    "a walk that ends on key frames"
    >:: decodes_to "walk"
          {|{"wild": "flee_and_go", "timed_sticks": [[0, 1, 2400]],
             "end": "keyframe",
             "keyframe": {"references": [
               {"image": "near.png", "min_inliers": 40},
               {"image": "far.png", "min_inliers": 30, "scale": [0.85, 1.15]}]}}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path =
                    Timed_sticks
                      [
                        {
                          x = 0.;
                          y = 1.;
                          right_stick = (0., 0.);
                          hold_ms = 2400;
                          jump = false;
                          dash = false;
                        };
                      ];
                  wild = Flee_and_go;
                  keyframe =
                    Some
                      {
                        references =
                          [
                            {
                              image = "near.png";
                              min_inliers = 40;
                              scale = None;
                              yaw_deg = None;
                            };
                            {
                              image = "far.png";
                              min_inliers = 30;
                              scale = Some { low = 0.85; high = 1.15 };
                              yaw_deg = None;
                            };
                          ];
                        frames = 2;
                      };
                }));
    "a key-frame end with no gate refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "timed_sticks": [[0, 1, 2400]],
             "end": "keyframe"}|}
          "\"end\": \"keyframe\" needs a \"keyframe\" object.";
    "a key-frame gate with no key-frame end refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "timed_sticks": [[0, 1, 2400]],
             "keyframe": {"references": [{"image": "a.png", "min_inliers": 4}]}}|}
          "\"keyframe\" belongs with \"end\": \"keyframe\".";
    "a key-frame end on legs refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "legs": [[0, 500]], "end": "keyframe",
             "keyframe": {"references": [{"image": "a.png", "min_inliers": 4}]}}|}
          "\"end\": \"keyframe\" needs \"timed_sticks\" and \"wild\": \
           \"flee_and_go\".";
    "a key frame with no reference refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "timed_sticks": [[0, 1, 2400]],
             "end": "keyframe", "keyframe": {"references": []}}|}
          "keyframe.needs 1 to 8 references.";
    "a key frame's upside-down window refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "timed_sticks": [[0, 1, 2400]],
             "end": "keyframe", "keyframe": {"references": [
               {"image": "a.png", "min_inliers": 4, "yaw_deg": [10, -10]}]}}|}
          "keyframe.references[0].yaw_deg must be [low, high] numbers, low <= \
           high.";
    "a key frame's unknown field refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "timed_sticks": [[0, 1, 2400]],
             "end": "keyframe", "keyframe": {"references": [
               {"image": "a.png", "min_inliers": 4, "inliers": 4}]}}|}
          "keyframe.references[0].inliers is not a known field.";
    "a key-frame pose check"
    >:: decodes_to "keyframe_pose"
          {|{"references": [{"image": "far.png", "min_inliers": 30,
                             "yaw_deg": [-5, 20]}]}|}
          (Move
             (Keyframe_pose
                {
                  gate =
                    {
                      references =
                        [
                          {
                            image = "far.png";
                            min_inliers = 30;
                            scale = None;
                            yaw_deg = Some { low = -5.; high = 20. };
                          };
                        ];
                      frames = 1;
                    };
                }));
    "a Pokémon dodging on legs refused"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "dodge_pokemon": true, "legs": [[0, 500]]}|}
          "\"dodge_pokemon\" needs \"timed_sticks\" and \"wild\": \
           \"flee_and_go\".";
    "a Pokémon dodging that would fight refused"
    >:: refused "walk"
          {|{"dodge_pokemon": true, "timed_sticks": [[0, 1, 2400]]}|}
          "\"dodge_pokemon\" needs \"timed_sticks\" and \"wild\": \
           \"flee_and_go\".";
    "a walk that fails on a wild battle after running"
    >:: decodes_to "walk"
          {|{"by": "ride", "wild": "abort", "legs": [[48.0, 2700]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  wild = Abort;
                  path = Legs [ { angle_deg = 48.; walk_ms = 2700 } ];
                }));
    "a wild abort and a wild_move together refused"
    >:: refused "walk" {|{"wild": "abort", "wild_move": 1, "legs": [[0, 500]]}|}
          "wild takes no wild_move beside it.";
    "a wild other than flee refused"
    >:: refused "walk" {|{"wild": "fight", "legs": [[0, 500]]}|}
          "wild must be \"flee\", \"flee_and_go\" or \"abort\".";
    "a wild give_up refused, as any unknown word"
    >:: refused "walk" {|{"wild": "give_up", "legs": [[0, 500]]}|}
          "wild must be \"flee\", \"flee_and_go\" or \"abort\".";
    "a wild that is not a string refused"
    >:: refused "walk" {|{"wild": true, "legs": [[0, 500]]}|}
          "wild must be \"flee\", \"flee_and_go\" or \"abort\".";
    "a wild and a wild_move together refused"
    >:: refused "walk" {|{"wild": "flee", "wild_move": 1, "legs": [[0, 500]]}|}
          "wild takes no wild_move beside it.";
    "on_foot named"
    >:: decodes_to "walk" {|{"by": "on_foot", "legs": [[0, 500]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [ { angle_deg = 0.; walk_ms = 500 } ];
                }));
    "a ride to a dialog refused"
    >:: refused "walk" {|{"by": "ride", "legs": [[0, 500]], "end": "dialog"}|}
          "a ride does not end in a dialog: ride to the spot, then walk on \
           foot to the talk.";
    "legs with map refused"
    >:: refused "walk" {|{"legs": [[0, 500]], "map": "poco_path"}|}
          "\"map\" only belongs with \"route\".";
    "a mode with no end"
    >:: refused "walk" {|{"legs": [[0, 0]], "mode": "directional"}|}
          "mode needs an \"end\".";
    "an end other than a dialog"
    >:: refused "walk" {|{"legs": [[0, 0]], "end": "fade_white"}|}
          "end must be \"dialog\", \"dialog_race\", \"dialog_if_any\", \
           \"enter_door\", \"area_change\", \"talk_probe\", \"battle\", \
           \"orthworm_in_sight\", \"titan_battle\", \
           \"objective_marker_shown\", \"objective_marker_near\", or \
           \"gym_icon_door\".";
    "dialog_race with default stick"
    >:: decodes_to "walk" {|{"legs": [], "end": "dialog_race"}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [];
                  until =
                    Some (Dialog_race { mode = Directional; stick = (0., 1.) });
                }));
    "dialog_race with backwards stick"
    >:: decodes_to "walk"
          {|{"legs": [], "end": "dialog_race", "stick": [0, -1]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path = Legs [];
                  until =
                    Some (Dialog_race { mode = Directional; stick = (0., -1.) });
                }));
    "stick with polled dialog refused"
    >:: refused "walk" {|{"legs": [], "end": "dialog", "stick": [0, -1]}|}
          "stick only belongs with \"end\": \"dialog_race\".";
    "out-of-range stick refused"
    >:: refused "walk" {|{"legs": [], "end": "dialog_race", "stick": [2, 0]}|}
          "stick components must be numbers in [-1, 1].";
    "an unknown mode"
    >:: refused "walk" {|{"legs": [[0, 0]], "end": "dialog", "mode": "run"}|}
          "mode must be \"directional\" or \"directional_spam_a\".";
    "a leg without its time"
    >:: refused "walk" {|{"legs": [[146.86]]}|}
          "legs[0] is not [angle degrees, walk ms].";
    "no legs or route"
    >:: refused "walk" {|{"end": "dialog"}|} "needs a path or a \"goal\".";
    "a goal walk: a point on the plane, flee and go"
    >:: refused "walk" {|{"goal": {"to": [1, 2]}}|}
          "\"goal\" needs \"wild\": \"flee_and_go\".";
    "a goal walk's hazards, as the plane has them" >:: goal_hazards;
    "a goal hazard of one kind of three"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "goal": {"to": [1, 2],
             "hazards": [{"id": "pit", "kind": "hole", "points": [[0, 1], [1, 1]]}]}}|}
          "goal.hazards[0].kind must be \"rock\", \"drop\" or \"wall\".";
    "a goal hazard of two points at least"
    >:: refused "walk"
          {|{"wild": "flee_and_go", "goal": {"to": [1, 2],
             "hazards": [{"id": "rim", "kind": "drop", "points": [[0, 1]]}]}}|}
          "goal.a hazard needs 2 points at least.";
    "timed sticks: a recorded sequence, waits as (0, 0) holds"
    >:: decodes_to "walk" {|{"timed_sticks": [[0, 1, 2412], [0, 0, 3612]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path =
                    Timed_sticks
                      [
                        {
                          x = 0.;
                          y = 1.;
                          right_stick = (0., 0.);
                          hold_ms = 2412;
                          jump = false;
                          dash = false;
                        };
                        {
                          x = 0.;
                          y = 0.;
                          right_stick = (0., 0.);
                          hold_ms = 3612;
                          jump = false;
                          dash = false;
                        };
                      ];
                }));
    "timed sticks with the right stick: [lx, ly, rx, ry, ms]"
    >:: decodes_to "walk"
          {|{"timed_sticks": [[0, 1, -0.5, 0.25, 120], [1, 0, 300]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path =
                    Timed_sticks
                      [
                        {
                          x = 0.;
                          y = 1.;
                          right_stick = (-0.5, 0.25);
                          hold_ms = 120;
                          jump = false;
                          dash = false;
                        };
                        {
                          x = 1.;
                          y = 0.;
                          right_stick = (0., 0.);
                          hold_ms = 300;
                          jump = false;
                          dash = false;
                        };
                      ];
                }));
    "a right stick tilt past 1 refused"
    >:: refused "walk" {|{"timed_sticks": [[0, 1, 0, 1.5, 120]]}|}
          "sticks[0] must be [x, y, hold_ms] or [x, y, right x, right y, \
           hold_ms], each tilt in [-1, 1].";
    "timed sticks beside sticks refused"
    >:: refused "walk"
          {|{"sticks": [[0, 1, 100]], "timed_sticks": [[0, 1, 100]]}|}
          "give only one of \"legs\", \"route\", \"sticks\", or \
           \"timed_sticks\".";
    "indoor sticks walk"
    >:: decodes_to "walk" {|{"sticks": [[-1, 0, 3200], [0, -1, 2400]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path =
                    Sticks
                      [
                        {
                          x = -1.;
                          y = 0.;
                          right_stick = (0., 0.);
                          hold_ms = 3200;
                          jump = false;
                          dash = false;
                        };
                        {
                          x = 0.;
                          y = -1.;
                          right_stick = (0., 0.);
                          hold_ms = 2400;
                          jump = false;
                          dash = false;
                        };
                      ];
                }));
    "sticks by named direction, beside a diagonal"
    >:: decodes_to "walk"
          {|{"sticks": [["forward", 2000], ["back", 0], ["left", 300],
                        ["right", 400], [0.5, 0.5, 600]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path =
                    Sticks
                      [
                        {
                          x = 0.;
                          y = 1.;
                          right_stick = (0., 0.);
                          hold_ms = 2000;
                          jump = false;
                          dash = false;
                        };
                        {
                          x = 0.;
                          y = -1.;
                          right_stick = (0., 0.);
                          hold_ms = 0;
                          jump = false;
                          dash = false;
                        };
                        {
                          x = -1.;
                          y = 0.;
                          right_stick = (0., 0.);
                          hold_ms = 300;
                          jump = false;
                          dash = false;
                        };
                        {
                          x = 1.;
                          y = 0.;
                          right_stick = (0., 0.);
                          hold_ms = 400;
                          jump = false;
                          dash = false;
                        };
                        {
                          x = 0.5;
                          y = 0.5;
                          right_stick = (0., 0.);
                          hold_ms = 600;
                          jump = false;
                          dash = false;
                        };
                      ];
                }));
    "a timed stick move's 6th element \"dash\" clicks the left stick"
    >:: test_dash_element;
    "a stick move with a jump (Cascarrafa's lift, the fork's checkpoint 35)"
    >:: decodes_to "walk"
          {|{"by": "ride", "sticks": [["forward", 1600, "jump"]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Sticks
                      [
                        {
                          x = 0.;
                          y = 1.;
                          right_stick = (0., 0.);
                          hold_ms = 1600;
                          jump = true;
                          dash = false;
                        };
                      ];
                }));
    "sticks by camera-relative degrees, the shared stick leg"
    >:: decodes_to "walk"
          {|{"sticks": [[0, 100], [90, 200], [-90, 300], [180, 400],
                        [60, 4000], [0, 1600, "jump"]]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path =
                    Sticks
                      (List.map
                         (fun (deg, hold_ms, jump) ->
                           let x, y = tilt deg in
                           {
                             x;
                             y;
                             right_stick = (0., 0.);
                             hold_ms;
                             jump;
                             dash = false;
                           })
                         [
                           (0., 100, false);
                           (90., 200, false);
                           (-90., 300, false);
                           (180., 400, false);
                           (60., 4000, false);
                           (0., 1600, true);
                         ]);
                }));
    ( "degree sticks tilt as named directions and 60 degrees" >:: fun _ ->
      assert_that
        (List.map tilt [ 0.; 90.; -90.; 180.; 60. ])
        (elements_are
           (List.map near_point
              [ (0., 1.); (1., 0.); (-1., 0.); (0., -1.); (0.8660254, 0.5) ]))
    );
    "a degree stick with a negative hold refused"
    >:: refused "walk" {|{"sticks": [[90, -1]]}|}
          "sticks[0]'s hold_ms must be non-negative.";
    "an unknown stick direction refused"
    >:: refused "walk" {|{"sticks": [["up", 2000]]}|}
          "sticks[0]: unknown direction \"up\" (expected forward, back, left \
           or right).";
    "a named stick with a negative hold refused"
    >:: refused "walk" {|{"sticks": [["forward", -1]]}|}
          "sticks[0]'s hold_ms must be non-negative.";
    "press_button with defaults"
    >:: decodes_to "press_button" {|{"button": "L"}|}
          (Dialog (Press_button { button = L; count = 1; wait_ms = 800 }));
    "mash_button with wait"
    >:: decodes_to "mash_button"
          {|{"button": "Plus", "duration_ms": 1000, "wait_ms": 500}|}
          (Dialog
             (Mash_button { button = Plus; duration_ms = 1000; wait_ms = 500 }));
    "unknown button refused"
    >:: refused "press_button" {|{"button": "Start"}|}
          "unknown button \"Start\".";
    "the mash: A only by default"
    >:: decodes_to "mash_until_overworld" {|{}|}
          (Dialog
             (Mash_until_overworld
                {
                  button = A;
                  b_after_a = false;
                  stop_on_overworld = false;
                  limit_ms = 360_000;
                }));
    "the mash: B only"
    >:: decodes_to "mash_until_overworld" {|{"button": "B"}|}
          (Dialog
             (Mash_until_overworld
                {
                  button = B;
                  b_after_a = false;
                  stop_on_overworld = false;
                  limit_ms = 360_000;
                }));
    "the mash: B after A"
    >:: decodes_to "mash_until_overworld" {|{"b_after_a": true}|}
          (Dialog
             (Mash_until_overworld
                {
                  button = A;
                  b_after_a = true;
                  stop_on_overworld = false;
                  limit_ms = 360_000;
                }));
    "the mash: stop_on_overworld"
    >:: decodes_to "mash_until_overworld" {|{"stop_on_overworld": true}|}
          (Dialog
             (Mash_until_overworld
                {
                  button = A;
                  b_after_a = false;
                  stop_on_overworld = true;
                  limit_ms = 360_000;
                }));
    "the mash: invalid stop_on_overworld refused"
    >:: refused "mash_until_overworld" {|{"stop_on_overworld": "yes"}|}
          "stop_on_overworld is not true or false.";
    "the mash: unknown button refused"
    >:: refused "mash_until_overworld" {|{"button": "Start"}|}
          "unknown button \"Start\".";
    "open_menu" >:: decodes_to "open_menu" {|{}|} (Menu Open_menu);
    "ensure_overworld"
    >:: decodes_to "ensure_overworld" {|{}|} (Menu Ensure_overworld);
    "dismount" >:: decodes_to "dismount" {|{}|} (Move Dismount);
    "olive_roll" >:: decodes_to "olive_roll" {|{}|} (Minigame Olive_roll);
    "esp_training" >:: decodes_to "esp_training" {|{}|} (Minigame Esp_training);
    "trainer_battle default heal_max_uses and terastallize"
    >:: decodes_to "trainer_battle" {|{}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer_battle with heal_max_uses"
    >:: decodes_to "trainer_battle" {|{"heal_max_uses": 5}|}
          (Battle
             (Trainer_battle
                {
                  heal =
                    [
                      {
                        item = Row 0;
                        trigger = Hp_yellow;
                        max_uses = 5;
                        stock = None;
                        hp_below = None;
                      };
                    ];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer_battle with terastallize"
    >:: decodes_to "trainer_battle" {|{"terastallize": true}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal = [];
                  terastallize = true;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer_battle with heal_max_uses and terastallize"
    >:: decodes_to "trainer_battle"
          {|{"heal_max_uses": 5, "terastallize": true}|}
          (Battle
             (Trainer_battle
                {
                  heal =
                    [
                      {
                        item = Row 0;
                        trigger = Hp_yellow;
                        max_uses = 5;
                        stock = None;
                        hp_below = None;
                      };
                    ];
                  partner_heal = [];
                  terastallize = true;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer battle can accept a challenge in its intro"
    >:: decodes_to "trainer_battle" {|{"confirm_intro": true}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = true;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer battle can wait longer for its next event"
    >:: decodes_to "trainer_battle" {|{"event_timeout_s": 600}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 600;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer battle can end at the talk after it"
    >:: decodes_to "trainer_battle"
          {|{"confirm_intro": true, "end_on_dialog": true}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = true;
                  end_on_dialog = true;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer battle in a double battle"
    >:: decodes_to "trainer_battle" {|{"confirm_intro": true, "double": true}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = true;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = true;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer_battle with a plan's move order"
    >:: decodes_to "trainer_battle" {|{"moves": [1, 0]}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 1; 0 ];
                  partner_moves = None;
                }));
    "trainer_battle with the partner's own moves"
    >:: decodes_to "trainer_battle"
          {|{"double": true, "partner_moves": [2, 0]}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = true;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = Some [ 2; 0 ];
                }));
    "trainer_battle with partner heal rules"
    >:: decodes_to "trainer_battle"
          {|{"double": true, "partner_heal": [{"use": "hp", "when": "hp_below", "hp_below": 60, "max_uses": 10}]}|}
          (Battle
             (Trainer_battle
                {
                  heal = [];
                  partner_heal =
                    [
                      {
                        item = Kind Hp_restore;
                        trigger = Hp_below;
                        max_uses = 10;
                        stock = None;
                        hp_below = Some 60;
                      };
                    ];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = true;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer_battle partner heal on poison refused"
    >:: refused "trainer_battle"
          {|{"partner_heal": [{"use": "poison_cure", "when": "poisoned", "max_uses": 1}]}|}
          "partner_heal rules must heal \"when\": \"hp_below\".";
    "trainer_battle repeated partner move refused"
    >:: refused "trainer_battle" {|{"partner_moves": [2, 2]}|}
          "partner_moves must be distinct move slots from 0 to 3.";
    "trainer_battle moves past slot 3 refused"
    >:: refused "trainer_battle" {|{"moves": [0, 4]}|}
          "moves must be distinct move slots from 0 to 3.";
    "trainer_battle repeated move refused"
    >:: refused "trainer_battle" {|{"moves": [1, 1]}|}
          "moves must be distinct move slots from 0 to 3.";
    "trainer_battle no moves refused"
    >:: refused "trainer_battle" {|{"moves": []}|}
          "moves must be a non-empty list of move slots.";
    "trainer_battle negative heal_max_uses refused"
    >:: refused "trainer_battle" {|{"heal_max_uses": -1}|}
          "heal_max_uses must be non-negative.";
    "trainer_battle with heal rules, in plan order"
    >:: decodes_to "trainer_battle"
          {|{"heal": [{"row": 2, "when": "poisoned", "max_uses": 2},
                      {"row": 0, "when": "hp_yellow", "max_uses": 3, "stock": 3}]}|}
          (Battle
             (Trainer_battle
                {
                  heal =
                    [
                      {
                        item = Row 2;
                        trigger = Poisoned;
                        max_uses = 2;
                        stock = None;
                        hp_below = None;
                      };
                      {
                        item = Row 0;
                        trigger = Hp_yellow;
                        max_uses = 3;
                        stock = Some 3;
                        hp_below = None;
                      };
                    ];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer_battle heal rules with HP limits"
    >:: decodes_to "trainer_battle"
          {|{"heal": [{"row": 2, "when": "poisoned", "max_uses": 2, "hp_below": 60},
                      {"row": 0, "when": "hp_below", "max_uses": 3, "hp_below": 35}]}|}
          (Battle
             (Trainer_battle
                {
                  heal =
                    [
                      {
                        item = Row 2;
                        trigger = Poisoned;
                        max_uses = 2;
                        stock = None;
                        hp_below = Some 60;
                      };
                      {
                        item = Row 0;
                        trigger = Hp_below;
                        max_uses = 3;
                        stock = None;
                        hp_below = Some 35;
                      };
                    ];
                  partner_heal = [];
                  terastallize = false;
                  terastallize_every_turn = false;
                  confirm_intro = false;
                  end_on_dialog = false;
                  event_timeout_s = 240;
                  double = false;
                  moves = [ 0; 2; 3; 1 ];
                  partner_moves = None;
                }));
    "trainer_battle heal when hp_below without a percent refused"
    >:: refused "trainer_battle"
          {|{"heal": [{"row": 0, "when": "hp_below", "max_uses": 1}]}|}
          "heal when hp_below needs hp_below.";
    "trainer_battle heal hp_below out of range refused"
    >:: refused "trainer_battle"
          {|{"heal": [{"row": 0, "when": "hp_below", "max_uses": 1, "hp_below": 0}]}|}
          "heal's hp_below must be a percent, 1 to 100.";
    "trainer_battle heal and heal_max_uses together refused"
    >:: refused "trainer_battle" {|{"heal": [], "heal_max_uses": 3}|}
          "give heal or heal_max_uses, not both.";
    "trainer_battle heal with an unknown trigger refused"
    >:: refused "trainer_battle"
          {|{"heal": [{"row": 2, "when": "burned", "max_uses": 1}]}|}
          "heal's when must be poisoned, hp_yellow or hp_below.";
    "trainer_battle heal with no uses refused"
    >:: refused "trainer_battle"
          {|{"heal": [{"row": 2, "when": "poisoned", "max_uses": 0}]}|}
          "heal's max_uses must be an integer of at least 1.";
    "trainer_battle heal with a negative row refused"
    >:: refused "trainer_battle"
          {|{"heal": [{"row": -1, "when": "poisoned", "max_uses": 1}]}|}
          "heal's row must be an integer of at least 0.";
    "trainer_battle heal that is not a list refused"
    >:: refused "trainer_battle" {|{"heal": {"row": 0}}|}
          "heal must be a list of rule objects.";
    "fly within Paldea: from Cortondo Gym, as 02.10 measured it"
    >:: fly_measured {|{"from": "cortondo_gym", "to": "naranja_uva_academy"}|}
          ~switch_to:None ~east_px:477. ~north_px:97.;
    "fly from Kitakami: Paldea's map, from Area Zero, as 02.13 measured it"
    >:: fly_measured {|{"from": "mossui_town", "to": "naranja_uva_academy"}|}
          ~switch_to:(Some Paldea) ~east_px:(-52.) ~north_px:(-321.);
    "fly from Blueberry: Paldea's map, from Area Zero"
    >:: fly_measured
          {|{"from": "blueberry_academy", "to": "naranja_uva_academy"}|}
          ~switch_to:(Some Paldea) ~east_px:(-52.) ~north_px:(-321.);
    ( "fly zoom out" >:: fun _ ->
      assert_that
        (decode "fly"
           {|{"from": "cortondo_gym", "to": "naranja_uva_academy", "zoom": "out"}|})
        (is_ok_and_holds
           (matching
              (function Move (Fly { zoom; _ }) -> Some zoom | _ -> None)
              (equal_to ~printer:show_map_zoom Zoom_out))) );
    "fly to an unknown place refused"
    >:: refused "fly" {|{"from": "cortondo_gym", "to": "naranja_academy"}|}
          "to: no fly place \"naranja_academy\"; did you mean \
           naranja_uva_academy?";
    "fly from a place with no point within its region refused"
    >:: refused "fly" {|{"from": "mossui_town", "to": "crystal_pool"}|}
          "cannot fly from mossui_town to crystal_pool: mossui_town has no \
           measured map point.";
    "fly with the old stick args refused"
    >:: refused "fly" {|{"from": "cortondo_gym", "to": "area_zero", "x": 1}|}
          "x is not a known field.";
    "mart: rows and prices from the 3-badge stock, cut to the budget"
    >:: decodes_to "mart"
          {|{"badges": 3, "budget": 5000, "items": [{"item": "super-potion", "quantity": 6}, {"item": "antidote", "quantity": 4}]}|}
          (Menu
             (Mart
                {
                  badges = 3;
                  budget = Some 5000;
                  buys =
                    [
                      {
                        row = 1;
                        item = "super-potion";
                        quantity = 6;
                        price = 700;
                      };
                      { row = 6; item = "antidote"; quantity = 4; price = 200 };
                    ];
                }));
    "mart: an item the 3-badge stock does not sell refused"
    >:: refused "mart"
          {|{"badges": 3, "items": [{"item": "full-heal", "quantity": 1}]}|}
          "no Pokémon Center item \"full-heal\"; did you mean burn-heal?";
    "mart with too few badges for any stock refused"
    >:: refused "mart"
          {|{"badges": 0, "items": [{"item": "potion", "quantity": 1}]}|}
          "no Pokémon Center stock is known for 0 badges.";
    "mart with an unknown field refused"
    >:: refused "mart" {|{"badges": 3, "items": [], "map": "x"}|}
          "map is not a known field.";
    "mart item with an unknown field refused"
    >:: refused "mart"
          {|{"badges": 3, "items": [{"item": "potion", "count": 1}]}|}
          "items[0].count is not a known field.";
    "fly unknown zoom refused"
    >:: refused "fly"
          {|{"from": "cortondo_gym", "to": "area_zero", "zoom": "far"}|}
          "unknown zoom \"far\" (expected keep, in, or out).";
    "fly_to_overlapping_flypoint"
    >:: decodes_to "fly_to_overlapping_flypoint" {|{}|}
          (Move Fly_to_overlapping_flypoint);
    "fly_to_overlapping_flypoint takes no args"
    >:: refused "fly_to_overlapping_flypoint" {|{"to": "area_zero"}|}
          "to is not a known field.";
  ]

(* What an event of a decoded plan does, for comparing a plan's events whole. *)
type step = Saved | Own of action | Other [@@deriving show]

let step (event : Sv_engine.Plan.event) =
  match event.kind with
  | Save -> Saved
  | Game action -> Own action
  | Talk | Answer _ | Scene | Named_action _ | Branch _ -> Other

(* Plan 99.55: its rock-spot walk ends on the two key frames, and a pose check
   follows. *)
let keyframe_plan _ =
  let plan =
    Sv_engine.Plan_decode.load
      "../../../programs/autostory/plans/99.55-area-zero-rock-spot-keyframe.plan.json"
  in
  let gates =
    match plan with
    | Ok (p : Sv_engine.Plan.t) ->
        List.filter_map
          (fun e ->
            match step e with
            | Own (Move (Walk { keyframe = Some g; _ })) ->
                Some ("walk", g.frames)
            | Own (Move (Keyframe_pose { gate })) -> Some ("pose", gate.frames)
            | _ -> None)
          p.checkpoint.events
    | Error e -> [ (e, 0) ]
  in
  assert_that gates
    (equal_to ~printer:[%show: (string * int) list]
       [ ("walk", 2); ("pose", 1) ])

let catch_tutorial_plan _ =
  let plan =
    Sv_engine.Plan_decode.load
      "../../../programs/autostory/plans/01.06-catch-tutorial.plan.json"
  in
  assert_that
    (Result.map
       (fun (p : Sv_engine.Plan.t) -> List.map step p.checkpoint.events)
       plan)
    (is_ok_and_holds
       (equal_to ~printer:[%show: step list]
          [
            Saved;
            Own
              (Move
                 (Walk
                    {
                      Sv_rules.Walk_args.default with
                      path =
                        Legs
                          [
                            { angle_deg = 268.33; walk_ms = 2500 };
                            { angle_deg = 311.87; walk_ms = 3900 };
                            { angle_deg = 337.08; walk_ms = 12000 };
                            { angle_deg = 282.65; walk_ms = 3500 };
                            { angle_deg = 346.82; walk_ms = 0 };
                          ];
                      until = Some (Dialog Directional);
                    }));
            Own
              (Dialog
                 (Mash_until_overworld
                    {
                      button = A;
                      b_after_a = true;
                      stop_on_overworld = false;
                      limit_ms = 360_000;
                    }));
            Own (Menu Ensure_overworld);
          ]))

let enter_door_case =
  "walk with enter_door end"
  >:: decodes_to "walk" {|{"legs": [[195.0, 0]], "end": "enter_door"}|}
        (Move
           (Walk
              {
                Sv_rules.Walk_args.default with
                path = Legs [ { angle_deg = 195.0; walk_ms = 0 } ];
                until = Some Enter_door;
              }))

(* A half-pixel aim offset prints as written, not rounded. *)
let gym_icon_door_text_case =
  "a Gym icon door walk's text keeps a half-pixel aim offset" >:: fun _ ->
  assert_that
    (Sv_rules.Walk_args.to_string
       {
         Sv_rules.Walk_args.default with
         path = Legs [];
         until = Some (Gym_icon_door { aim_offset_px = (-9., -5.5) });
       })
    (equal_to ~printer:Fun.id "walk until gym_icon_door(-9,-5.5)")

let battle_cases =
  [
    "a ride route into a battle"
    >:: decodes_to "walk"
          {|{"map": "west_province_one", "by": "ride", "end": "battle",
             "route": [{"name": "summit", "to": [10, 20]}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Route
                      {
                        map = "west_province_one";
                        start = None;
                        dash_from_px = None;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "summit";
                              pin = { x = 10.; y = 20. };
                              stop_radius = 0.;
                              confirm = false;
                              steady = false;
                              aim = false;
                            };
                          ];
                      };
                  until = Some Battle;
                }));
    "a ride route from its start spot"
    >:: decodes_to "walk"
          {|{"map": "west_province_one", "by": "ride", "start": [606, 908],
             "route": [{"name": "road", "to": [622, 914]}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  by = Ride;
                  path =
                    Route
                      {
                        map = "west_province_one";
                        start = Some { x = 606.; y = 908. };
                        dash_from_px = None;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "road";
                              pin = { x = 622.; y = 914. };
                              stop_radius = 0.;
                              confirm = false;
                              steady = false;
                              aim = false;
                            };
                          ];
                      };
                }));
    "a start that is not a point refused"
    >:: refused "walk"
          {|{"map": "m", "start": [1], "route": [{"name": "a", "to": [1, 2]}]}|}
          "start must be [x, y] numbers.";
    "a start with no start_unread is read"
    >:: start_decodes
          {|{"map": "m", "start": [3, 4], "route": [{"name": "a", "to": [1, 2]}]}|}
          ~start:(Some (3., 4.))
          ~start_unread:false;
    "an unread start decodes"
    >:: start_decodes
          {|{"map": "m", "start": [3, 4], "start_unread": true,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          ~start:(Some (3., 4.))
          ~start_unread:true;
    "start_unread false decodes as a read start"
    >:: start_decodes
          {|{"map": "m", "start": [3, 4], "start_unread": false,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          ~start:(Some (3., 4.))
          ~start_unread:false;
    "start_unread with no start refused"
    >:: refused "walk"
          {|{"map": "m", "start_unread": true,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "start_unread needs a start.";
    "a start_unread that is not a boolean refused"
    >:: refused "walk"
          {|{"map": "m", "start": [3, 4], "start_unread": "yes",
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "start_unread must be true or false.";
    "a ride's ride_speed decodes"
    >:: ride_speed_decodes
          {|{"map": "m", "by": "ride", "ride_speed": 10.5,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          ~ride_speed:(Some 10.5);
    "ride_speed by dash refused"
    >:: refused "walk"
          {|{"map": "m", "by": "dash", "ride_speed": 18,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "\"ride_speed\" belongs with by \"ride\".";
    "ride_speed beside dash_from_px refused"
    >:: refused "walk"
          {|{"map": "m", "by": "ride", "ride_speed": 10, "dash_from_px": 80,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "give only one of \"ride_speed\" and \"dash_from_px\".";
    "a ride with no ride_speed has none"
    >:: ride_speed_decodes
          {|{"map": "m", "by": "ride", "route": [{"name": "a", "to": [1, 2]}]}|}
          ~ride_speed:None;
    "ride_speed on foot refused"
    >:: refused "walk"
          {|{"map": "m", "ride_speed": 10,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "\"ride_speed\" belongs with by \"ride\".";
    "ride_speed on legs refused"
    >:: refused "walk"
          {|{"by": "ride", "ride_speed": 10, "legs": [[90, 3000]]}|}
          "\"ride_speed\" needs a \"route\".";
    "a ride_speed of 0 refused"
    >:: refused "walk"
          {|{"map": "m", "by": "ride", "ride_speed": 0,
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "ride_speed must be a positive number.";
    "a ride_speed that is not a number refused"
    >:: refused "walk"
          {|{"map": "m", "by": "ride", "ride_speed": "slow",
             "route": [{"name": "a", "to": [1, 2]}]}|}
          "ride_speed must be a positive number.";
    "legs into a battle refused"
    >:: refused "walk" {|{"legs": [[0, 500]], "end": "battle"}|}
          "\"end\": \"battle\" needs a \"route\".";
    "sticks into a battle refused"
    >:: refused "walk" {|{"sticks": [["forward", 500]], "end": "battle"}|}
          "\"end\": \"battle\" needs a \"route\".";
    "a mode with a battle refused"
    >:: refused "walk"
          {|{"map": "poco_path", "route": [{"name": "a", "to": [1, 2]}],
             "end": "battle", "mode": "directional"}|}
          "mode and stick do not belong with \"end\": \"battle\".";
  ]

let titan_cases =
  [
    "a titan battle with defaults"
    >:: decodes_to "titan_battle" {|{}|}
          (Battle
             (Titan_battle
                {
                  phases = 1;
                  ends = Closing_dialog;
                  double_phases = [];
                  unlocks = [];
                  moves = [ 0; 2; 3; 1 ];
                }));
    "Bombirdier's two phases"
    >:: decodes_to "titan_battle" {|{"phases": 2}|}
          (Battle
             (Titan_battle
                {
                  phases = 2;
                  ends = Closing_dialog;
                  double_phases = [];
                  unlocks = [];
                  moves = [ 0; 2; 3; 1 ];
                }));
    "a first phase that ends in the overworld"
    >:: decodes_to "titan_battle" {|{"end": "overworld"}|}
          (Battle
             (Titan_battle
                {
                  phases = 1;
                  ends = Overworld;
                  double_phases = [];
                  unlocks = [];
                  moves = [ 0; 2; 3; 1 ];
                }));
    "Bombirdier's second phase a double battle"
    >:: decodes_to "titan_battle" {|{"phases": 2, "double_phases": [2]}|}
          (Battle
             (Titan_battle
                {
                  phases = 2;
                  ends = Closing_dialog;
                  double_phases = [ 2 ];
                  unlocks = [];
                  moves = [ 0; 2; 3; 1 ];
                }));
    "a titan battle with a plan's move order"
    >:: decodes_to "titan_battle" {|{"moves": [2]}|}
          (Battle
             (Titan_battle
                {
                  phases = 1;
                  ends = Closing_dialog;
                  double_phases = [];
                  unlocks = [];
                  moves = [ 2 ];
                }));
    "Klawf's win unlocks dash"
    >:: decodes_to "titan_battle" {|{"unlocks": ["dash"]}|}
          (Battle
             (Titan_battle
                {
                  phases = 1;
                  ends = Closing_dialog;
                  double_phases = [];
                  unlocks = [ Dash ];
                  moves = [ 0; 2; 3; 1 ];
                }));
    "an unknown ability unlocked refused"
    >:: refused "titan_battle" {|{"unlocks": ["fly"]}|}
          "unlocks: unknown ability \"fly\".";
    "unlocks that are not a list refused"
    >:: refused "titan_battle" {|{"unlocks": "dash"}|}
          "unlocks is not a list of strings.";
    "a double phase past the last refused"
    >:: refused "titan_battle" {|{"phases": 2, "double_phases": [3]}|}
          "double_phases must be phase numbers from 1 to 2.";
    "no phases refused"
    >:: refused "titan_battle" {|{"phases": 0}|} "phases must be at least 1.";
    "an unknown end refused"
    >:: refused "titan_battle" {|{"end": "battle"}|}
          "end must be \"dialog\" or \"overworld\".";
    "an unknown field refused"
    >:: refused "titan_battle" {|{"double": true}|}
          "double is not a known field.";
  ]

let barrage_cases =
  [
    "a barrage's steps with the fork's waits"
    >:: decodes_to "star_barrage"
          {|{"steps": [["hold", 2000], ["face", 188.2], ["face", 90],
                       ["lets_go"]]}|}
          (Minigame
             (Star_barrage
                {
                  steps = [ Hold 2000; Face 188.2; Face 90.; Lets_go ];
                  lets_go_wait_ms = 6000;
                  end_wait_ms = 20000;
                }));
    "a barrage's own waits"
    >:: decodes_to "star_barrage"
          {|{"steps": [["lets_go"]], "lets_go_wait_ms": 5000,
             "end_wait_ms": 0}|}
          (Minigame
             (Star_barrage
                { steps = [ Lets_go ]; lets_go_wait_ms = 5000; end_wait_ms = 0 }));
    "a barrage's explicit wait step"
    >:: decodes_to "star_barrage"
          {|{"steps": [["lets_go"], ["wait", 8000]], "lets_go_wait_ms": 0}|}
          (Minigame
             (Star_barrage
                {
                  steps = [ Lets_go; Wait 8000 ];
                  lets_go_wait_ms = 0;
                  end_wait_ms = 20000;
                }));
    "no steps refused"
    >:: refused "star_barrage" {|{"steps": []}|}
          "steps must be a list of at least one step.";
    "an unknown step refused"
    >:: refused "star_barrage" {|{"steps": [["run", 1000]]}|}
          "steps must be [\"hold\", ms], [\"face\", degrees], [\"lets_go\"] or \
           [\"wait\", ms].";
    "a negative wait refused"
    >:: refused "star_barrage" {|{"steps": [["lets_go"]], "end_wait_ms": -1}|}
          "end_wait_ms must be a non-negative integer.";
  ]

let box_zone ~box ~row count =
  Result.get_ok (Sv_rules.Transfer_zone.make ~box ~row ~count)

let remember_cases =
  [
    "lead with the member whose moves show these types"
    >:: decodes_to "lead_with"
          {|{"moves": ["fire", "normal", "normal", "dark"]}|}
          (Menu (Lead_with { moves = [ Fire; Normal; Normal; Dark ] }));
    "lead_with: an unknown type refused"
    >:: refused "lead_with" {|{"moves": ["sound"]}|}
          "moves: unknown move type \"sound\".";
    "lead_with: no moves refused"
    >:: refused "lead_with" {|{"moves": []}|}
          "moves must list 1 to 4 move types.";
    "party check: each slot's moves, top first"
    >:: decodes_to "party_check"
          {|{"slots": [{"slot": 1, "moves": ["fire", "fire", "normal", "dark"]},
                       {"slot": 2, "moves": ["normal", "flying"]}]}|}
          (Menu
             (Party_check
                {
                  slots =
                    [
                      { slot = 1; moves = [ Fire; Fire; Normal; Dark ] };
                      { slot = 2; moves = [ Normal; Flying ] };
                    ];
                }));
    "seek_camera: a landmark looked for, then aligned"
    >:: decodes_to "seek_camera"
          {|{"template": "rock.png",
             "area": {"x": 0, "y": 0, "w": 1920, "h": 900},
             "target_x": 1150, "tolerance_px": 40,
             "match": "ncc", "min_score": 0.6}|}
          (Move
             (Seek_camera
                {
                  landmark =
                    {
                      template = "rock.png";
                      area = { x = 0; y = 0; w = 1920; h = 900 };
                      target_x = 1150;
                      tolerance_px = 40;
                      matcher = Grey_ncc { min_score = 0.6; scales = [ 1. ] };
                    };
                }));
    "align_camera: a landmark's template, area and target"
    >:: decodes_to "align_camera"
          {|{"template": "river-rocks-far-ledge.png",
             "area": {"x": 0, "y": 0, "w": 1920, "h": 500},
             "target_x": 900, "tolerance_px": 40,
             "match": "ncc", "min_score": 0.6}|}
          (Move
             (Align_camera
                {
                  landmark =
                    {
                      template = "river-rocks-far-ledge.png";
                      area = { x = 0; y = 0; w = 1920; h = 500 };
                      target_x = 900;
                      tolerance_px = 40;
                      matcher = Grey_ncc { min_score = 0.6; scales = [ 1. ] };
                    };
                }));
    "align_camera: the item beam read by colour, its foot's x the target"
    >:: decodes_to "align_camera"
          {|{"reader": "item_beam",
             "area": {"x": 1250, "y": 300, "w": 670, "h": 500},
             "target_x": 1850, "tolerance_px": 40}|}
          (Move
             (Align_camera
                {
                  landmark =
                    {
                      template = "item_beam";
                      area = { x = 1250; y = 300; w = 670; h = 500 };
                      target_x = 1850;
                      tolerance_px = 40;
                      matcher = Colour_reader;
                    };
                }));
    "align_camera: a reader SV does not have refused"
    >:: refused "align_camera"
          {|{"reader": "huts", "area": {"x": 0, "y": 0, "w": 100, "h": 100},
             "target_x": 10, "tolerance_px": 40}|}
          "reader must be one of the game's landmark readers: item_beam.";
    "align_camera: a reader with a template's match refused"
    >:: refused "align_camera"
          {|{"reader": "item_beam", "match": "ncc",
             "area": {"x": 0, "y": 0, "w": 100, "h": 100},
             "target_x": 10, "tolerance_px": 40}|}
          "match does not go with reader.";
    "align_camera: a tolerance the shortest tap jumps over refused"
    >:: refused "align_camera"
          {|{"template": "a.png", "area": {"x": 0, "y": 0, "w": 100, "h": 100},
             "target_x": 10, "tolerance_px": 20}|}
          "tolerance_px 20 is under half the shortest tap's 70 px: the aim \
           would bounce across the target.";
    "party_check: no slots refused"
    >:: refused "party_check" {|{"slots": []}|}
          "slots must list at least one slot.";
    "party_check: a slot past the party refused"
    >:: refused "party_check" {|{"slots": [{"slot": 7, "moves": ["fire"]}]}|}
          "slots[0].slot must be a party slot from 1 to 6.";
    "box_deposit: the default zone, box 31's top row"
    >:: decodes_to "box_deposit" {|{"count": 5}|}
          (Menu (Box_deposit (box_zone ~box:31 ~row:0 5)));
    "box_withdraw: a zone of the plan's own"
    >:: decodes_to "box_withdraw" {|{"count": 3, "box": 2, "row": 4}|}
          (Menu (Box_withdraw (box_zone ~box:2 ~row:4 3)));
    "box_deposit: a count past the row refused"
    >:: refused "box_deposit" {|{"count": 7}|}
          "transfer zone: 7 slots is not 1 to 6.";
    "box_withdraw: box 33 refused"
    >:: refused "box_withdraw" {|{"count": 5, "box": 33}|}
          "transfer zone: box 33 is not 1 to 32.";
    "box_withdraw: no count refused"
    >:: refused "box_withdraw" {|{"box": 31}|} "count is missing.";
    "party_check: a slot listed twice refused"
    >:: refused "party_check"
          {|{"slots": [{"slot": 1, "moves": ["fire"]},
                       {"slot": 1, "moves": ["dark"]}]}|}
          "slots: a party slot is listed twice.";
    "party_check: five moves refused"
    >:: refused "party_check"
          {|{"slots": [{"slot": 1, "moves": ["fire", "fire", "normal", "dark", "dark"]}]}|}
          "slots[0].moves must list 1 to 4 move types.";
    "remember a move into a free slot, forget_slot left out"
    >:: decodes_to "remember_moves"
          {|{"member": 1, "moves": [{"row": 0, "type": "fire"}]}|}
          (Menu
             (Remember_moves
                {
                  member = 1;
                  moves =
                    [ { row = Some 0; move_type = Fire; forget_slot = None } ];
                }));
    "remember two moves, the second over slot 1, a null forget_slot"
    >:: decodes_to "remember_moves"
          {|{"member": 3, "moves": [
               {"row": 2, "type": "psychic", "forget_slot": null},
               {"row": 5, "type": "dark", "forget_slot": 1}]}|}
          (Menu
             (Remember_moves
                {
                  member = 3;
                  moves =
                    [
                      { row = Some 2; move_type = Psychic; forget_slot = None };
                      { row = Some 5; move_type = Dark; forget_slot = Some 1 };
                    ];
                }));
    "a move with no row: the first row of its type"
    >:: decodes_to "remember_moves"
          {|{"member": 1, "moves": [{"type": "dark", "forget_slot": 2}]}|}
          (Menu
             (Remember_moves
                {
                  member = 1;
                  moves =
                    [ { row = None; move_type = Dark; forget_slot = Some 2 } ];
                }));
    "member past slot 6 refused"
    >:: refused "remember_moves"
          {|{"member": 7, "moves": [{"row": 0, "type": "fire"}]}|}
          "member must be a party slot from 1 to 6.";
    "no moves refused"
    >:: refused "remember_moves" {|{"member": 1, "moves": []}|}
          "moves must list at least one move.";
    "an unknown type refused"
    >:: refused "remember_moves"
          {|{"member": 1, "moves": [{"row": 0, "type": "sound"}]}|}
          "moves[0].type: unknown move type \"sound\".";
    "forget_slot 5 refused"
    >:: refused "remember_moves"
          {|{"member": 1, "moves": [{"row": 0, "type": "fire",
                                     "forget_slot": 5}]}|}
          "moves[0].forget_slot must be a move slot from 1 to 4, or null.";
    "a negative row refused"
    >:: refused "remember_moves"
          {|{"member": 1, "moves": [{"row": -1, "type": "fire"}]}|}
          "moves[0].row must be 0 or more, or null.";
  ]

let white_triangle_cases =
  [
    "mash A into the hide-and-seek: the fork's 200 s"
    >:: decodes_to "mash_until_white_triangle" {|{"button": "A"}|}
          (Dialog (Mash_until_white_triangle { button = A; limit_ms = 200_000 }));
    "mash B after a battle: the fork's 100 s"
    >:: decodes_to "mash_until_white_triangle" {|{"button": "B"}|}
          (Dialog (Mash_until_white_triangle { button = B; limit_ms = 100_000 }));
    "a limit of its own"
    >:: decodes_to "mash_until_white_triangle"
          {|{"button": "B", "limit_ms": 30000}|}
          (Dialog (Mash_until_white_triangle { button = B; limit_ms = 30_000 }));
    "no button refused"
    >:: refused "mash_until_white_triangle" {|{}|} "button is missing.";
    "a button other than A or B refused"
    >:: refused "mash_until_white_triangle" {|{"button": "X"}|}
          "button must be \"A\" or \"B\".";
    "a zero limit refused"
    >:: refused "mash_until_white_triangle" {|{"button": "A", "limit_ms": 0}|}
          "limit_ms must be positive.";
  ]

let prompt_cases =
  [
    "the defaults: 2 s without the arrow, the fork's 60 s"
    >:: decodes_to "mash_until_prompt" {|{}|}
          (Dialog
             (Mash_until_prompt
                { answers = []; settle_ms = 2_000; limit_ms = 60_000 }));
    "a settle and limit of its own"
    >:: decodes_to "mash_until_prompt"
          {|{"settle_ms": 1500, "limit_ms": 30000}|}
          (Dialog
             (Mash_until_prompt
                { answers = []; settle_ms = 1_500; limit_ms = 30_000 }));
    "answers with default waits"
    >:: decodes_to "mash_until_prompt" {|{"answers": [0, 1, -1, 1]}|}
          (Dialog
             (Mash_until_prompt
                {
                  answers = [ 0; 1; -1; 1 ];
                  settle_ms = 2_000;
                  limit_ms = 60_000;
                }));
    "empty answers refused"
    >:: refused "mash_until_prompt" {|{"answers": []}|}
          "answers must be a non-empty list of integers.";
    "non-integer answer refused"
    >:: refused "mash_until_prompt" {|{"answers": [0, "Down"]}|}
          "answers must hold integers only.";
    "a zero settle refused"
    >:: refused "mash_until_prompt" {|{"settle_ms": 0}|}
          "settle_ms must be positive.";
    "a zero limit refused"
    >:: refused "mash_until_prompt" {|{"limit_ms": 0}|}
          "limit_ms must be positive.";
    "a button refused: A is the only one pressed"
    >:: refused "mash_until_prompt" {|{"button": "B"}|}
          "button is not a known field.";
  ]

let pick_place_in_academy_cases =
  [
    "the schoolyard, at most 15 Downs"
    >:: decodes_to "pick_place_in_academy"
          {|{"place": "schoolyard", "max_presses": 15}|}
          (Menu (Pick_place_in_academy { place = Schoolyard; max_presses = 15 }));
    "the principal's office, 10 Downs at most"
    >:: decodes_to "pick_place_in_academy"
          {|{"place": "principal_office", "max_presses": 10}|}
          (Menu
             (Pick_place_in_academy
                { place = Principal_office; max_presses = 10 }));
    "an unknown place refused"
    >:: refused "pick_place_in_academy" {|{"place": "art_room"}|}
          "unknown place \"art_room\" (only \"schoolyard\" and \
           \"principal_office\" can be picked).";
    "a zero max_presses refused"
    >:: refused "pick_place_in_academy"
          {|{"place": "schoolyard", "max_presses": 0}|}
          "max_presses must be positive.";
    "a negative max_presses refused"
    >:: refused "pick_place_in_academy"
          {|{"place": "schoolyard", "max_presses": -3}|}
          "max_presses must be positive.";
  ]

let refusing_choice_cases =
  [
    "the default: A starts the talk, the fork's 60 s"
    >:: decodes_to "talk_refusing_choice" {|{}|}
          (Dialog
             (Talk_refusing_choice
                {
                  wait_for_talk = false;
                  pass_on_no_talk = false;
                  limit_ms = 60_000;
                }));
    "a talk the game starts, a limit of its own"
    >:: decodes_to "talk_refusing_choice"
          {|{"wait_for_talk": true, "limit_ms": 30000}|}
          (Dialog
             (Talk_refusing_choice
                {
                  wait_for_talk = true;
                  pass_on_no_talk = false;
                  limit_ms = 30_000;
                }));
    "a talk that may start none"
    >:: decodes_to "talk_refusing_choice" {|{"pass_on_no_talk": true}|}
          (Dialog
             (Talk_refusing_choice
                {
                  wait_for_talk = false;
                  pass_on_no_talk = true;
                  limit_ms = 60_000;
                }));
    "a zero limit refused"
    >:: refused "talk_refusing_choice" {|{"limit_ms": 0}|}
          "limit_ms must be positive.";
    "a settle refused: the choice is read, not timed"
    >:: refused "talk_refusing_choice" {|{"settle_ms": 2000}|}
          "settle_ms is not a known field.";
  ]

let dialog_if_any_cases =
  [
    "dialog_if_any after a route ending on a confirm waypoint"
    >:: decodes_to "walk"
          {|{"map": "m", "end": "dialog_if_any",
             "route": [{"name": "a", "to": [1, 2], "confirm": true}]}|}
          (Move
             (Walk
                {
                  Sv_rules.Walk_args.default with
                  path =
                    Route
                      {
                        map = "m";
                        start = None;
                        dash_from_px = None;
                        start_unread = false;
                        ride_speed = None;
                        waypoints =
                          [
                            {
                              name = "a";
                              pin = { x = 1.; y = 2. };
                              stop_radius = 0.;
                              confirm = true;
                              steady = false;
                              aim = false;
                            };
                          ];
                      };
                  until = Some Dialog_if_any;
                }));
    "dialog_if_any whose last waypoint is not a confirm one refused"
    >:: refused "walk"
          {|{"map": "m", "end": "dialog_if_any",
             "route": [{"name": "a", "to": [1, 2], "confirm": true},
                       {"name": "b", "to": [3, 4]}]}|}
          "\"end\": \"dialog_if_any\" needs a \"route\" whose last waypoint \
           has \"confirm\": true, so a walk with no talk passes on a confirmed \
           arrival.";
    "dialog_if_any after legs refused"
    >:: refused "walk" {|{"legs": [[0, 500]], "end": "dialog_if_any"}|}
          "\"end\": \"dialog_if_any\" needs a \"route\" whose last waypoint \
           has \"confirm\": true, so a walk with no talk passes on a confirmed \
           arrival.";
    "dialog_if_any on a ride refused"
    >:: refused "walk"
          {|{"map": "m", "by": "ride", "end": "dialog_if_any",
             "route": [{"name": "a", "to": [1, 2], "confirm": true}]}|}
          "a ride does not end in a dialog: ride to the spot, then walk on \
           foot to the talk.";
    "dialog_if_any with a mode refused"
    >:: refused "walk"
          {|{"map": "m", "end": "dialog_if_any", "mode": "directional",
             "route": [{"name": "a", "to": [1, 2], "confirm": true}]}|}
          "mode and stick do not belong with \"end\": \"dialog_if_any\".";
  ]

let () =
  run_test_tt_main
    ("SV plan format"
    >::: decode_cases @ stay_centred_cases @ dialog_if_any_cases @ battle_cases
         @ titan_cases @ barrage_cases @ remember_cases @ white_triangle_cases
         @ prompt_cases @ refusing_choice_cases @ pick_place_in_academy_cases
         @ [
             enter_door_case;
             gym_icon_door_text_case;
             "01.06's plan: save, walk, mash, verify overworld"
             >:: catch_tutorial_plan;
             "99.55's plan: a key-frame walk, then a pose check"
             >:: keyframe_plan;
           ])
