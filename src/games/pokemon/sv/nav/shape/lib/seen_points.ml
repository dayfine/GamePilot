type shift = { dx : float; dy : float; miss : float }

type shifts = {
  taken_ms : float;
  since_ms : float;
  step : int;
  cols : int;
  shifts : shift array;
}

type t = {
  t_ms : float;
  dt_ms : float;
  move : Camera_move.t;
  share : float;
  ran : float * float;
  points : (Space.vector * bool) list;
}

(* A picture's point as a share of its width and height. *)
type place = { across : float; down : float }
type box = { left : float; right : float; top : float; bottom : float }

(* At any tilt of the camera. *)
let player = { left = 0.44; right = 0.56; top = 0.44; bottom = 1. }
let minimap = { left = 0.8; right = 1.; top = 0.69; bottom = 1. }
let words = { left = 0.21; right = 0.72; top = 0.75; bottom = 0.95 }

let within { across; down } box =
  box.left <= across && across < box.right && box.top <= down
  && down < box.bottom

let covered place = List.exists (within place) [ player; minimap; words ]

type size = { width : float; height : float; focal : float }

let ratio =
  let wide = 16. and high = 9. in
  wide /. high

let size_of s =
  let width = float_of_int (s.cols * s.step) in
  {
    width;
    height = width /. ratio;
    focal = Sv_rules.Camera_focal.px ~width_px:width;
  }

type match_ = { x : float; y : float; old_x : float; old_y : float }

let place size x y = { across = x /. size.width; down = y /. size.height }
let edge_px = 1.
let most_miss_px = 1.

let usable size (s : shift) m =
  s.miss < most_miss_px && m.old_x > edge_px
  && m.old_x < size.width -. 1. -. edge_px
  && m.old_y > edge_px
  && m.old_y < size.height -. 1. -. edge_px
  && (not (covered (place size m.x m.y)))
  && not (covered (place size m.old_x m.old_y))

let matches size s =
  let first = s.step / 2 in
  Array.to_seqi s.shifts
  |> Seq.filter_map (fun (i, (shift : shift)) ->
         let x = float_of_int (first + (s.step * (i mod s.cols)))
         and y = float_of_int (first + (s.step * (i / s.cols))) in
         let m = { x; y; old_x = x +. shift.dx; old_y = y +. shift.dy } in
         if usable size shift m then Some m else None)
  |> List.of_seq

let half = 0.5

let ray size x y =
  {
    Space.x = (x -. (size.width *. half)) /. size.focal;
    y = (y -. (size.height *. half)) /. size.focal;
    z = 1.;
  }

let seen size m : Camera_move.seen =
  { now = ray size m.x m.y; before = ray size m.old_x m.old_y }

(* What is far off moves by the turn alone, and it stands high in the picture. *)
let far_above = 0.35

(* Too few to tell the turn by the middle one of. *)
let least_far = 60

let turn_of_far size matches =
  let far = List.filter (fun m -> m.y < far_above *. size.height) matches in
  if List.length far <= least_far then 0.
  else
    List.map (fun m -> (m.old_x -. m.x) /. size.focal) far
    |> Middle_value.median |> Option.value ~default:0.

let least_matches = 40

let camera_move size matches =
  if List.length matches < least_matches then None
  else
    Camera_move.find ~focal:size.focal ~turn:(turn_of_far size matches)
      (Array.of_list (List.map (seen size) matches))

let pace_per_ms = 0.00097

(* About where the camera follows on level ground. Its place for each tilt is
   the caller's to say; a turn between two pictures is too small to need it. *)
let camera_behind = 0.65

(* How the camera moves about a standing player when the view turns. *)
let swing turn = (-.camera_behind *. sin turn, camera_behind *. (cos turn -. 1.))

(* Never none at all, or every depth would be 0. *)
let least_way = 0.03

(* The camera's way such that the player's own is as long as the pace makes it. *)
let camera_way (move : Camera_move.t) ~dt_ms =
  let run = pace_per_ms *. dt_ms and right, ahead = swing move.turn in
  let along = (sin move.way *. right) +. (cos move.way *. ahead) in
  let left =
    (along *. along) -. (right *. right) -. (ahead *. ahead) +. (run *. run)
  in
  Float.max least_way (along +. sqrt (Float.max 0. left))

(* What a match must be for its depth to be worth anything. *)
type sound = {
  nearest : float;
  farthest : float;
  least_shift_px : float;
  most_off_px : float;
}

let sound =
  { nearest = 0.2; farthest = 6.; least_shift_px = 0.4; most_off_px = 1.5 }

(* The lower part of the picture, as a share of its height. *)
let feet_below = 0.45
let least_size = 1e-9

let point size ~turned ~toward ~way m =
  let { Camera_move.now; before } = seen size m in
  let far = Space.apply turned now in
  let side = Space.cross before far and line = Space.cross toward far in
  let size2 = Float.max (least_size *. least_size) (Space.dot side side) in
  let depth = -.(Space.dot side (Space.cross before toward) /. size2) *. way in
  let shifted =
    size.focal
    *. Float.hypot ((far.x /. far.z) -. before.x) ((far.y /. far.z) -. before.y)
  and off =
    Float.abs (Space.dot line before)
    /. Float.max least_size (Float.hypot line.x line.y)
    *. size.focal
  in
  if
    depth > sound.nearest && depth < sound.farthest
    && shifted > sound.least_shift_px
    && off < sound.most_off_px
  then
    Some
      ( { Space.x = now.x *. depth; y = now.y *. depth; z = depth },
        m.y > feet_below *. size.height )
  else None

let wrap_rad angle =
  let full = 2. *. Float.pi in
  let shifted = Float.rem (angle +. Float.pi) full in
  (if shifted < 0. then shifted +. full else shifted) -. Float.pi

(* Epipolar residuals do not tell +toward from -toward: when the player slides
   backward down a steep slope, the fit stays near way = 0 and every ground
   point gets negative depth. Pick whichever sign puts more points in front. *)
let placed s size matches ({ move; share } : Camera_move.fit) =
  let turned = Camera_move.turned move in
  let read_for (m : Camera_move.t) =
    let way = camera_way m ~dt_ms:s.since_ms in
    let toward = Camera_move.toward m in
    (m, way, List.filter_map (point size ~turned ~toward ~way) matches)
  in
  let ((_, _, fwd_pts) as fwd) = read_for move in
  let rev_move = { move with way = wrap_rad (move.way +. Float.pi) } in
  let ((_, _, rev_pts) as rev) = read_for rev_move in
  let move, way, points =
    if List.length rev_pts > List.length fwd_pts then rev else fwd
  in
  let right, ahead = swing move.turn in
  {
    t_ms = s.taken_ms;
    dt_ms = s.since_ms;
    move;
    share;
    ran = ((way *. sin move.way) -. right, (way *. cos move.way) -. ahead);
    points;
  }

let read s =
  let size = size_of s in
  let matches = matches size s in
  camera_move size matches |> Option.map (placed s size matches)

(* On the ground, so that a few wrong ones do not move their middle one. *)
let least_points = 40

(* Nearer the camera than this, what shows is no ground. *)
let least_below = 0.05

(* The player ran as much slower than the pace as the ground then seems lower. *)
let ran_under { move; ran = right, ahead; points; _ } ~height =
  let below ((p : Space.vector), low) =
    if low then Some ((p.y *. cos move.dip) +. (p.z *. sin move.dip)) else None
  in
  let ground = List.filter_map below points in
  match Middle_value.median ground with
  | Some seems when List.length ground >= least_points && seems > least_below ->
      let share = height /. seems and aside, back = swing move.turn in
      Some
        ( ((right +. aside) *. share) -. aside,
          ((ahead +. back) *. share) -. back )
  | Some _ | None -> None
