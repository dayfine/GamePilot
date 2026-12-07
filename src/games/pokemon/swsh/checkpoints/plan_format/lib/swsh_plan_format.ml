open Engine_plan_format
open Plan_fields
module T = Swsh_rules
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let pose_of_plan = Zone_pose_decode.pose_of_plan
let start_of_plan = pose_of_plan

let end_event ~where args =
  let* name = F.string ~where "end" args in
  match (name, Engine_rules.Stick_endpoint.of_name name) with
  | "done", _ -> Ok (None, false)
  | "wall", _ -> Ok (None, true)
  | _, Some event -> Ok (Some event, false)
  | _, None ->
      F.error
        "%send must be fade_white, fade_black, dialog, prompt, wall or done."
        where

let walk_style ~where args =
  match F.string_opt ~where "style" args with
  | Ok (None | Some "steer") -> Ok T.Steer
  | Ok (Some "free_camera") -> Ok T.Free_camera
  | Ok (Some _) -> F.error "%sstyle must be steer or free_camera." where
  | Error reason -> Error reason

let duration ~where args name =
  let* value = optional ~where name args F.int in
  let ms = Option.value ~default:0 value in
  if ms < 0 then F.error "%s%s must be nonnegative." where name else Ok ms

let bounded_legs ~where args ~earliest_end_ms =
  let* legs = Stick_leg_decode.legs ~where args in
  match List.rev legs with
  | [] -> F.error "%slegs must contain at least one leg." where
  | _ when List.exists (fun leg -> leg.Engine_rules.Stick_leg.walk_ms <= 0) legs
    ->
      F.error "%slegs must have positive durations." where
  | last :: _ when last.walk_ms < earliest_end_ms ->
      F.error "%searliest_end_ms exceeds the last leg." where
  | _ -> Ok legs

(* Only the stall check sees a wall, so a walk to a wall keeps it. *)
let stall_check ~where args ~stop_on_wall =
  let* check = F.bool_or ~where ~default:true "stall_check" args in
  if stop_on_wall && not check then
    F.error "%sstall_check cannot be false with end wall." where
  else Ok check

let walk_args ~where args =
  let* () =
    known_fields_only ~where
      [
        "legs";
        "end";
        "style";
        "wait_before_ms";
        "earliest_end_ms";
        "stall_check";
      ]
      args
  in
  let* style = walk_style ~where args in
  let* endpoint, stop_on_wall = end_event ~where args in
  let* stall_check = stall_check ~where args ~stop_on_wall in
  let* wait_before_ms = duration ~where args "wait_before_ms" in
  let* earliest_end_ms = duration ~where args "earliest_end_ms" in
  let+ legs = bounded_legs ~where args ~earliest_end_ms in
  ({
     legs;
     style;
     endpoint;
     stop_on_wall;
     stall_check;
     wait_before_ms;
     earliest_end_ms;
   }
    : T.walk)

let walk ~where args =
  Result.map (fun w -> T.Action.Walk w) (walk_args ~where args)

let walk_clearing_battles ~where args =
  Result.map (fun w -> T.Action.Walk_clearing_battles w) (walk_args ~where args)

let last_stop ~where args =
  let* name = F.string_opt ~where "end" args in
  match name with
  | None -> Ok None
  | Some name -> (
      let named stop = T.Route_stop.name stop = name in
      match List.find_opt named T.Route_stop.all with
      | Some stop -> Ok (Some stop)
      | None ->
          F.error "%send must be wall, dialog, door, trainer_pan or time." where
      )

let route_node ~where args name =
  let* node = F.string ~where name args in
  if node = "" then F.error "%s%s must name a map node." where name else Ok node

let walk_route ~where args =
  let* () =
    known_fields_only ~where [ "map"; "from"; "to"; "end"; "style" ] args
  in
  let* map = route_node ~where args "map" in
  let* from_node = route_node ~where args "from" in
  let* to_node = route_node ~where args "to" in
  let* route_style = walk_style ~where args in
  let+ last_stop = last_stop ~where args in
  T.Action.Walk_route { map; from_node; to_node; route_style; last_stop }

let mash_until_overworld ~where args =
  let* () = known_fields_only ~where [ "b_after_a"; "timeout_ms" ] args in
  let* b_after_a = F.bool_or ~where ~default:false "b_after_a" args in
  let+ timeout_ms = optional ~where "timeout_ms" args F.int in
  T.Action.Mash_until_overworld { b_after_a; timeout_ms }

let open_menu ~where args =
  let+ () = known_fields_only ~where [] args in
  T.Action.Open_menu

let turn_camera ~where args =
  let* () = known_fields_only ~where [ "x"; "hold_ms" ] args in
  let* x =
    match F.find "x" args with
    | Some (`Float x) -> Ok x
    | Some (`Int x) -> Ok (float_of_int x)
    | _ -> F.error "%sx must be a number." where
  in
  let* hold_ms = F.int ~where "hold_ms" args in
  if x = 0. || x < -1. || x > 1. then
    F.error "%sx must be in -1..1 and not 0." where
  else if hold_ms <= 0 then F.error "%shold_ms must be positive." where
  else Ok (T.Action.Turn_camera { x; hold_ms })

let landmark_fields =
  [ "template"; "area"; "target_x"; "tolerance_px"; "max_score" ]

(* The template-match score the station clock showed on its runs was
   0.001-0.006, frames facing elsewhere 0.02 or more. *)
let default_max_score = 0.012

let template_name ~where args =
  let* name = F.string ~where "template" args in
  if
    Filename.check_suffix name ".png"
    && (not (String.contains name '/'))
    && not (String.contains name '\\')
  then Ok name
  else F.error "%stemplate must be a .png file name in the game's assets." where

let area ~where args =
  match F.find "area" args with
  | Some (`Assoc box) ->
      let where = where ^ "area." in
      let* () = known_fields_only ~where [ "x"; "y"; "w"; "h" ] box in
      let* x = F.int ~where "x" box in
      let* y = F.int ~where "y" box in
      let* w = F.int ~where "w" box in
      let+ h = F.int ~where "h" box in
      ({ x; y; w; h } : Camera_aim.box)
  | _ -> F.error "%sarea must be an object {x, y, w, h}." where

let max_score ~where args =
  match F.find "max_score" args with
  | None -> Ok default_max_score
  | Some (`Float s) when s > 0. -> Ok s
  | Some _ -> F.error "%smax_score must be a positive number." where

let align_camera ~where args =
  let* () = known_fields_only ~where landmark_fields args in
  let* template = template_name ~where args in
  let* area = area ~where args in
  let* target_x = F.int ~where "target_x" args in
  let* tolerance_px = F.int ~where "tolerance_px" args in
  let* max_score = max_score ~where args in
  let landmark : Camera_aim.landmark =
    { template; area; target_x; tolerance_px; max_score }
  in
  match Camera_aim.check_tolerance T.camera_tap_rate landmark with
  | Ok () -> Ok (T.Action.Align_camera { landmark })
  | Error detail -> F.error "%s%s" where detail

(* A step is a look and a hold of up to about 2.5 s, most of them half a
   second: 600 steps outlast the engine's default event limit. *)
let default_herd_max_steps = 600
let default_herd_stall_steps = 15
let default_herd_lanes = 4
let default_herd_step_ms = 500
let default_herd_lane_ms = 1000
let default_herd_max_sweeps = 3

let positive_count ~where args name ~default =
  let* value = optional ~where name args F.int in
  match value with
  | None -> Ok default
  | Some n when n > 0 -> Ok n
  | Some _ -> F.error "%s%s must be positive." where name

let herd_fields =
  [
    "max_steps";
    "stall_steps";
    "lanes";
    "step_ms";
    "lane_ms";
    "max_sweeps";
    "south_wall";
    "side";
  ]

let herd_side ~where args =
  let* name = F.string_opt ~where "side" args in
  match name with
  | None -> Ok None
  | Some "west" -> Ok (Some T.West)
  | Some "east" -> Ok (Some T.East)
  | Some _ -> F.error "%sside must be west or east." where

let herd_wooloo ~where args =
  let* () = known_fields_only ~where herd_fields args in
  let count = positive_count ~where args in
  let* max_steps = count "max_steps" ~default:default_herd_max_steps in
  let* stall_steps = count "stall_steps" ~default:default_herd_stall_steps in
  let* lanes = count "lanes" ~default:default_herd_lanes in
  let* step_ms = count "step_ms" ~default:default_herd_step_ms in
  let* lane_ms = count "lane_ms" ~default:default_herd_lane_ms in
  let* max_sweeps = count "max_sweeps" ~default:default_herd_max_sweeps in
  let* south_wall = F.bool_or ~where ~default:false "south_wall" args in
  let+ side = herd_side ~where args in
  T.Action.Herd_wooloo
    {
      max_steps;
      stall_steps;
      lanes;
      step_ms;
      lane_ms;
      max_sweeps;
      south_wall;
      side;
    }

let action_of_plan ~game:_ = function
  | "walk" -> Some walk
  | "walk_clearing_battles" -> Some walk_clearing_battles
  | "walk_route" -> Some walk_route
  | "mash_until_overworld" -> Some mash_until_overworld
  | "open_menu" -> Some open_menu
  | "turn_camera" -> Some turn_camera
  | "align_camera" -> Some align_camera
  | "herd_wooloo" -> Some herd_wooloo
  | _ -> None

module End =
  With_position_decode.Make
    (Zone_pose_decode)
    (struct
      type t = unit

      let keys = []
      let promises_of_plan ~where:_ _ = Ok ()
    end)

let postconditions_of_plan = End.postconditions_of_plan
