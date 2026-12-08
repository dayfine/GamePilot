open Engine_plan_format
open Plan_fields
module T = Swsh_rules
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let pose_of_plan = Zone_pose_decode.pose_of_plan
let start_of_plan = pose_of_plan

(* How the walk ends: its last leg's event, a wall, its area's banner, or
   running out of legs. *)
type walk_end = {
  endpoint : Engine_rules.Stick_endpoint.t option;
  stop_on_wall : bool;
  stop_on_area : bool;
}

let end_event ~where args =
  let* name = F.string ~where "end" args in
  let ends ?(wall = false) ?(area = false) endpoint =
    Ok { endpoint; stop_on_wall = wall; stop_on_area = area }
  in
  match (name, Engine_rules.Stick_endpoint.of_name name) with
  | "done", _ -> ends None
  | "wall", _ -> ends ~wall:true None
  | "area", _ -> ends ~area:true None
  | _, Some event -> ends (Some event)
  | _, None ->
      F.error
        "%send must be fade_white, fade_black, dialog, prompt, wall, area or \
         done."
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

(* A leg may add the right stick held with it: [angle, ms, x] or
   [angle, ms, x, y]. *)
let stick_axis ~where i name = function
  | `Int v when abs v <= 1 -> Ok (float_of_int v)
  | `Float v when Float.abs v <= 1. -> Ok v
  | _ -> F.error "%slegs[%d]'s camera %s is not a number in -1..1." where i name

let camera_stick ~where i = function
  | [ x ] -> Result.map (fun x -> (x, 0.)) (stick_axis ~where i "x" x)
  | [ x; y ] ->
      let* x = stick_axis ~where i "x" x in
      let+ y = stick_axis ~where i "y" y in
      (x, y)
  | _ -> F.error "%slegs[%d] has more than four numbers." where i

let camera_leg ~where i = function
  | `List (angle :: ms :: (_ :: _ as camera)) ->
      let* leg = Stick_leg_decode.leg ~where i (`List [ angle; ms ]) in
      Result.map (fun stick -> (leg, stick)) (camera_stick ~where i camera)
  | row ->
      Result.map
        (fun leg -> (leg, (0., 0.)))
        (Stick_leg_decode.leg ~where i row)

let camera_legs ~where args =
  let* legs = F.field ~where "legs" args in
  match legs with
  | `List rows -> F.mapi_list (camera_leg ~where) rows
  | _ -> F.error "%slegs is not a list of legs." where

let camera ~where ~style legs =
  let sticks = List.map snd legs in
  if List.for_all (fun stick -> stick = (0., 0.)) sticks then Ok []
  else if style = T.Steer then
    F.error "%sa leg's camera needs style free_camera." where
  else Ok sticks

let bounded_legs ~where legs ~earliest_end_ms =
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

(* An area is checked by its banner, so only a measured one is accepted. *)
let area ~where args ~stop_on_area =
  let* name = F.string_opt ~where "area" args in
  match name with
  | None when stop_on_area -> F.error "%send area needs an area." where
  | None -> Ok None
  | Some name -> (
      match Swsh_readers.Area_banner.shows name with
      | Ok _ -> Ok (Some name)
      | Error reason -> F.error "%sarea: %s" where reason)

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
        "area";
      ]
      args
  in
  let* style = walk_style ~where args in
  let* { endpoint; stop_on_wall; stop_on_area } = end_event ~where args in
  let* stall_check = stall_check ~where args ~stop_on_wall in
  let* wait_before_ms = duration ~where args "wait_before_ms" in
  let* earliest_end_ms = duration ~where args "earliest_end_ms" in
  let* area = area ~where args ~stop_on_area in
  let* camera_legs = camera_legs ~where args in
  let* legs = bounded_legs ~where (List.map fst camera_legs) ~earliest_end_ms in
  let+ camera = camera ~where ~style camera_legs in
  ({
     legs;
     camera;
     style;
     endpoint;
     stop_on_wall;
     stop_on_area;
     stall_check;
     wait_before_ms;
     earliest_end_ms;
     area;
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

let toggle_bike ~where args =
  let+ () = known_fields_only ~where [] args in
  T.Action.Toggle_bike

let tilt_y ~where args =
  match F.find "y" args with
  | Some (`Float y) when y <> 0. && Float.abs y <= 1. -> Ok y
  | Some (`Int y) when abs y = 1 -> Ok (float_of_int y)
  | _ -> F.error "%sgive deg to turn, or y in -1..1 (not 0) to tilt." where

let turn_camera ~where args =
  let* () = known_fields_only ~where [ "deg"; "y"; "hold_ms" ] args in
  if F.has "deg" args then
    let* deg = F.int ~where "deg" args in
    if deg = 0 || F.has "y" args || F.has "hold_ms" args then
      F.error "%sdeg must be nonzero, without y or hold_ms." where
    else Ok (T.Action.Turn_camera { deg })
  else
    let* y = tilt_y ~where args in
    let* hold_ms = F.int ~where "hold_ms" args in
    if hold_ms <= 0 then F.error "%shold_ms must be positive." where
    else Ok (T.Action.Tilt_camera { y; hold_ms })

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

let herd_fields = [ "side" ]

let herd_side ~where args =
  let* name = F.string_opt ~where "side" args in
  match name with
  | None -> Ok None
  | Some "west" -> Ok (Some T.West)
  | Some "east" -> Ok (Some T.East)
  | Some _ -> F.error "%sside must be west or east." where

let herd_wooloo ~where args =
  let* () = known_fields_only ~where herd_fields args in
  let+ side = herd_side ~where args in
  T.Action.Herd_wooloo { side }

let action_of_plan ~game:_ = function
  | "walk" -> Some walk
  | "walk_clearing_battles" -> Some walk_clearing_battles
  | "walk_route" -> Some walk_route
  | "mash_until_overworld" -> Some mash_until_overworld
  | "open_menu" -> Some open_menu
  | "turn_camera" -> Some turn_camera
  | "toggle_bike" -> Some toggle_bike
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
