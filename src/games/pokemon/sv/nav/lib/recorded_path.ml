module Walk = Sv_rules.Walk_args

type point = float * float
type segment = { a : point; b : point; from : float; len : float }

type t = {
  points : point array;  (** at least one *)
  parts : segment array;  (** at least one *)
  ends : bool;
}

let ms_per_s = 1000.
let half_turn = 180.
let radians d = d *. Float.pi /. half_turn
let degrees r = r *. half_turn /. Float.pi
let dir h = (cos (radians h), sin (radians h))

(* A stick this small does not move the player. *)
let still = 0.2

(* A camera turn is followed in steps this long. *)
let step_ms = 20.

let wrap a =
  let a = Float.rem a (2. *. half_turn) in
  if a > half_turn then a -. (2. *. half_turn)
  else if a <= -.half_turn then a +. (2. *. half_turn)
  else a

let bearing (x0, y0) (x1, y1) = degrees (Float.atan2 (y1 -. y0) (x1 -. x0))
let gap (x0, y0) (x1, y1) = Float.hypot (x1 -. x0) (y1 -. y0)

(* The path's parts, each with how far along the path it starts; a path of one
   point is a part along its last heading. *)
let pairs points =
  let n = max 0 (Array.length points - 1) in
  let all = List.init n (fun i -> (points.(i), points.(i + 1))) in
  List.filter (fun (a, b) -> gap a b > 0.) all

let rec chain from = function
  | [] -> []
  | (a, b) :: rest ->
      let len = gap a b in
      { a; b; from; len } :: chain (from +. len) rest

let parts_of points ~last_heading =
  let x, y = points.(0) and dx, dy = dir last_heading in
  let pairs =
    match pairs points with [] -> [ ((x, y), (x +. dx, y +. dy)) ] | l -> l
  in
  Array.of_list (chain 0. pairs)

let make points ~ends ~last_heading =
  { points; parts = parts_of points ~last_heading; ends }

let straight ~length =
  if Float.is_finite length then
    make [| (0., 0.); (length, 0.) |] ~ends:true ~last_heading:0.
  else make [| (0., 0.); (1., 0.) |] ~ends:false ~last_heading:0.

let tilt (m : Walk.stick_move) = Float.hypot m.x m.y
let stick_deg (m : Walk.stick_move) = degrees (Float.atan2 m.x m.y)

let yaw_rate (yaw : Sv_rules.camera_yaw) (m : Walk.stick_move) =
  if tilt m >= still then yaw.running else yaw.standing

(* Degrees the move turns the camera from [from_ms] to [to_ms] into it. *)
let move_yaw yaw (m : Walk.stick_move) ~from_ms ~to_ms =
  let turning =
    Float.min to_ms (float_of_int m.hold_ms)
    -. Float.max from_ms yaw.Sv_rules.dead_ms
  in
  if turning > 0. then fst m.right_stick *. yaw_rate yaw m *. turning else 0.

type pen = { at : point; camera : float; heading : float; trail : point list }

(* [ms] of a move from [at_ms] into it: the camera turned, the player run at the
   turn's middle. *)
let run_ms yaw pen (m : Walk.stick_move) ~at_ms ms =
  let yaw = move_yaw yaw m ~from_ms:at_ms ~to_ms:(at_ms +. ms) in
  let camera = pen.camera +. yaw in
  if tilt m < still then { pen with camera }
  else
    let heading = pen.camera +. (yaw /. 2.) +. stick_deg m in
    let d = Float.min 1. (tilt m) *. ms /. ms_per_s in
    let dx, dy = dir heading and x, y = pen.at in
    let at = (x +. (d *. dx), y +. (d *. dy)) in
    { at; camera; heading; trail = at :: pen.trail }

let rec play_move yaw pen (m : Walk.stick_move) ~at_ms =
  let left = float_of_int m.hold_ms -. at_ms in
  if left <= 0. then pen
  else
    let ms = if fst m.right_stick = 0. then left else Float.min step_ms left in
    play_move yaw (run_ms yaw pen m ~at_ms ms) m ~at_ms:(at_ms +. ms)

let rec dedupe = function
  | a :: (b :: _ as rest) when a = b -> dedupe rest
  | a :: rest -> a :: dedupe rest
  | [] -> []

let of_moves ?(yaw = Sv_rules.camera_yaw) moves =
  let start =
    { at = (0., 0.); camera = 0.; heading = 0.; trail = [ (0., 0.) ] }
  in
  let pen =
    List.fold_left (fun pen m -> play_move yaw pen m ~at_ms:0.) start moves
  in
  make
    (Array.of_list (dedupe (List.rev pen.trail)))
    ~ends:true ~last_heading:pen.heading

let of_points points =
  let points = match dedupe points with [] -> [ (0., 0.) ] | l -> l in
  make (Array.of_list points) ~ends:true ~last_heading:0.

let shifted t (dx, dy) =
  let by (x, y) = (x +. dx, y +. dy) in
  {
    t with
    points = Array.map by t.points;
    parts = Array.map (fun s -> { s with a = by s.a; b = by s.b }) t.parts;
  }

let ends t = t.ends
let end_point t = t.points.(Array.length t.points - 1)

let length t =
  let last = t.parts.(Array.length t.parts - 1) in
  last.from +. last.len

type place = { along : float; across : float; heading : float }

(* The point against one part, past its ends when it is the first or last. *)
let against ~first ~last s (px, py) =
  let ax, ay = s.a and bx, by = s.b in
  let ux = (bx -. ax) /. s.len and uy = (by -. ay) /. s.len in
  let rx = px -. ax and ry = py -. ay in
  let on = (rx *. ux) +. (ry *. uy) in
  let on = if first then on else Float.max 0. on in
  let on = if last then on else Float.min s.len on in
  let cx = rx -. (on *. ux) and cy = ry -. (on *. uy) in
  let side = if (ry *. ux) -. (rx *. uy) < 0. then -1. else 1. in
  ( Float.hypot cx cy,
    {
      along = s.from +. on;
      across = side *. Float.hypot cx cy;
      heading = bearing s.a s.b;
    } )

let place t p =
  let n = Array.length t.parts in
  let best = ref (against ~first:true ~last:(n = 1) t.parts.(0) p) in
  Array.iteri
    (fun i s ->
      let d, pl = against ~first:(i = 0) ~last:(i = n - 1) s p in
      if d < fst !best then best := (d, pl))
    t.parts;
  snd !best

let point_at t along =
  let n = Array.length t.parts in
  let rec find i =
    let s = t.parts.(i) in
    if along <= s.from +. s.len || i = n - 1 then s else find (i + 1)
  in
  let s = find 0 in
  let ax, ay = s.a and dx, dy = dir (bearing s.a s.b) in
  let k = along -. s.from in
  (ax +. (k *. dx), ay +. (k *. dy))

let camera_turn ?(yaw = Sv_rules.camera_yaw) moves ~from_ms ~to_ms =
  let turn (start, turned) (m : Walk.stick_move) =
    let from_ms = from_ms -. start and to_ms = to_ms -. start in
    (start +. float_of_int m.hold_ms, turned +. move_yaw yaw m ~from_ms ~to_ms)
  in
  snd (List.fold_left turn (0., 0.) moves)
