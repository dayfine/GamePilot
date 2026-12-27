module Path = Planned_path
module Motion = Sv_motion.Motion
module Walk = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route

type laid = {
  moves : Walk.stick_move list;
  line : Sv_motion.Recorded_path.t;
  ends_facing : float;
}

type camera_wish = As_it_is | Tilt of { by : float; from : float }

let tilted motion wish moves =
  match wish with
  | As_it_is -> moves
  | Tilt { by; from } ->
      Sv_motion.Camera_pushes.tilt_while_running motion moves ~tilt:by
        ~tilt_now:from

let of_sticks motion ~before ~camera ~(from : Sv_motion.Goal_walk.pose) moves =
  {
    moves = tilted motion camera moves;
    line = Motion.line motion ~before from moves;
    ends_facing = (Motion.pose_after motion ~before from moves).heading;
  }

let ms_per_s = 1000.

(* The camera stays: the left stick is aimed at each point from the last. *)
let rec aimed_at (from : Sv_motion.Goal_walk.pose) = function
  | [] -> []
  | (point : Route.point) :: rest ->
      let far = Route.distance { x = from.x; y = from.y } point in
      let x, y = Aimed_stick.toward (Walk_aim.off_course from point) in
      let hold_ms = Float.to_int (Float.round (far *. ms_per_s)) in
      let move : Walk.stick_move =
        { x; y; right_stick = (0., 0.); hold_ms; jump = false; dash = false }
      in
      move :: aimed_at { from with x = point.x; y = point.y } rest

(* A place the player already is at asks for no move. *)
let rec apart from = function
  | [] -> []
  | point :: rest when Route.distance from point = 0. -> apart from rest
  | point :: rest -> point :: apart point rest

let through motion ~before (path : Path.t) =
  let points = apart { x = path.from.x; y = path.from.y } path.points in
  let moves =
    match path.camera with
    | Turns ->
        Walk_aim.through motion ~before path.from points
        |> Result.value ~default:[]
    | Follows -> Aimed_legs.through motion ~before path.from points
    | Stays -> aimed_at path.from points
  in
  match path.ending with
  | Last_point -> moves
  | After_ms ms -> Sv_motion.Stick_moves.first ~hold_ms:ms moves

let places_of motion ~before from moves =
  let { Ground_room.every_ms; for_ms } = Ground_room.looked_along in
  let place (p : Sv_motion.Goal_walk.pose) : Route.point =
    { x = p.x; y = p.y }
  in
  Motion.along motion ~before ~every_ms ~for_ms from moves |> List.map place

let runs motion ~before (path : Path.t) : Path.run option =
  match through motion ~before path with
  | [] -> None
  | moves ->
      let places = places_of motion ~before path.from moves in
      Some { places; lasts_ms = Sv_motion.Stick_moves.total_ms moves }

let lay motion ~before ~camera (path : Path.t) =
  of_sticks motion ~before ~camera ~from:path.from (through motion ~before path)
