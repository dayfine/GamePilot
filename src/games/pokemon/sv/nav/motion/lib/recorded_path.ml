type point = float * float

type segment = {
  a : point;
  b : point;
  from : float;
  len : float;
  heading : float;
}

type t = {
  points : point array;  (** at least one *)
  parts : segment array;  (** at least one *)
  ends : bool;
}

let half_turn = 180.
let radians d = d *. Float.pi /. half_turn
let degrees r = r *. half_turn /. Float.pi
let dir h = (cos (radians h), sin (radians h))

let wrap a =
  let a = Float.rem a (2. *. half_turn) in
  if a > half_turn then a -. (2. *. half_turn)
  else if a <= -.half_turn then a +. (2. *. half_turn)
  else a

let bearing (x0, y0) (x1, y1) = degrees (Float.atan2 (y1 -. y0) (x1 -. x0))
let gap (x0, y0) (x1, y1) = Float.hypot (x1 -. x0) (y1 -. y0)

(* The path's parts, each with how far along the path it starts; a path of one
   point is a part along the heading given. *)
let pairs points =
  let n = max 0 (Array.length points - 1) in
  let all = List.init n (fun i -> (points.(i), points.(i + 1))) in
  List.filter (fun (a, b) -> gap a b > 0.) all

let rec chain from = function
  | [] -> []
  | (a, b) :: rest ->
      let len = gap a b in
      { a; b; from; len; heading = bearing a b } :: chain (from +. len) rest

let parts_of ?(heading = 0.) points =
  let x, y = points.(0) and dx, dy = dir heading in
  let pairs =
    match pairs points with [] -> [ ((x, y), (x +. dx, y +. dy)) ] | l -> l
  in
  Array.of_list (chain 0. pairs)

let make ?heading points ~ends =
  { points; parts = parts_of ?heading points; ends }

let straight ~length =
  if Float.is_finite length then make [| (0., 0.); (length, 0.) |] ~ends:true
  else make [| (0., 0.); (1., 0.) |] ~ends:false

let rec dedupe = function
  | a :: (b :: _ as rest) when a = b -> dedupe rest
  | a :: rest -> a :: dedupe rest
  | [] -> []

let of_points ?heading points =
  let points = match dedupe points with [] -> [ (0., 0.) ] | l -> l in
  make ?heading (Array.of_list points) ~ends:true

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
      heading = s.heading;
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
  let ax, ay = s.a and dx, dy = dir s.heading in
  let k = along -. s.from in
  (ax +. (k *. dx), ay +. (k *. dy))
