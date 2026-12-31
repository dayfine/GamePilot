type place = { ran_ms : float; right : float; ahead : float }

type t = {
  here : place;
  heading : float;  (** from the first picture's, in radians *)
  before : place list;  (** the newest first *)
}

let kept_ms = 25_000.
let first = { ran_ms = 0.; right = 0.; ahead = 0. }
let start = { here = first; heading = 0.; before = [ first ] }

(* Over a longer time the camera turns too much to tell how it moved. *)
let longest_ms = 600.

(* No player runs faster: a reading beyond it is wrong. *)
let fastest_per_ms = 0.0011

let slowed (right, ahead) ~ms =
  let far = Float.hypot right ahead and most = fastest_per_ms *. ms in
  if far <= most then (right, ahead)
  else (right *. most /. far, ahead *. most /. far)

(* The first place at least this long ago closes the list. *)
let rec within ms here = function
  | place :: _ when here.ran_ms -. place.ran_ms >= ms -> [ place ]
  | place :: older -> place :: within ms here older
  | [] -> []

let moved t (seen : Seen_points.t) (right, ahead) =
  let heading = t.heading +. seen.move.turn in
  let c = cos heading and s = sin heading in
  let here =
    {
      ran_ms = t.here.ran_ms +. seen.dt_ms;
      right = t.here.right +. (right *. c) +. (ahead *. s);
      ahead = t.here.ahead +. (ahead *. c) -. (right *. s);
    }
  in
  { here; heading; before = here :: within kept_ms here t.before }

let add ~camera_at t (seen : Seen_points.t) =
  if seen.dt_ms > longest_ms then t
  else
    let camera = camera_at (Space.degrees seen.move.dip) in
    Seen_points.ran_under seen ~height:camera.Ground_points.height
    |> Option.value ~default:(0., 0.)
    |> slowed ~ms:seen.dt_ms |> moved t seen

let from here place =
  Float.hypot (place.right -. here.right) (place.ahead -. here.ahead)

let in_ms ms { here; before; _ } =
  if here.ran_ms < ms then None
  else
    within ms here before
    |> List.fold_left (fun far place -> Float.max far (from here place)) 0.
    |> Option.some
