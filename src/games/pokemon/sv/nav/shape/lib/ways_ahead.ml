type found = Blocked | Drop | Edge | Clear | Unseen
type way = { turn : float; found : found; at : float }

(* The player's own body, which stands before the camera. *)
type body = { beside : float; behind : float; ahead : float; from : float }

let body = { beside = 0.35; behind = -0.3; ahead = 0.8; from = 0.1 }

let of_player (p : Ground_points.point) =
  Float.abs p.right < body.beside && p.ahead < body.ahead && p.rise > body.from

let half = 0.5
let strip = 0.15
let strips = 26

type strip = { far : float; low : float; high : float }
type shares = { floor : float; top : float }

(* Which of a strip's points tell its floor and its top. *)
let shares = { floor = 0.2; top = 0.85 }

let strip_at i rises =
  let far = (float_of_int i +. half) *. strip in
  match
    ( Middle_value.at_share shares.floor rises,
      Middle_value.at_share shares.top rises )
  with
  | Some low, Some high -> Some { far; low; high }
  | _ -> None

type polar = { angle : float; off : float; rise : float }

let polar (p : Ground_points.point) =
  {
    angle = Space.degrees (Float.atan2 p.right p.ahead);
    off = Float.hypot p.right p.ahead;
    rise = p.rise;
  }

let strips_of points ~turn ~half =
  let rises = Array.make strips [] in
  List.iter
    (fun p ->
      let i = int_of_float (p.off /. strip) in
      if Float.abs (p.angle -. turn) < half && i < strips then
        rises.(i) <- p.rise :: rises.(i))
    points;
  Array.to_list rises |> List.mapi strip_at |> List.filter_map Fun.id

(* What the player runs up and down. A slope is in heights over lengths. *)
type runnable = { up : float; down : float; slack : float }

let runnable = { up = 0.6; down = 0.9; slack = 0.08 }

(* What stands in the way: how far over the floor expected there, how far over
   what is before it, and how low the floor beyond it stays if it was only a
   point read wrong. *)
type rock = {
  tall : float;
  growth : float;  (** a share of [tall] more, each length further off *)
  upright : float;
  gone_again : float;
}

let rock = { tall = 0.25; growth = 0.15; upright = 0.35; gone_again = 0.04 }

(* Where the floor ends: so far down, or so long unseen. *)
type floor_end = {
  sunk : float;
  hole : float;
  growth : float;  (** of [hole] alone, each length further off *)
}

let floor_end = { sunk = 0.45; hole = 0.45; growth = 0.15 }
let first_strip = 1.
let close_by = 0.3
let nearest_stop = 0.05

(* How many strips before and beyond one belong to the same rock, and how many
   beyond it tell whether the floor goes on there. *)
let on_the_same = 2.
let on_the_floor_after = 3.

(* How far the walk outward has come: over what floor, sloping how. *)
type walked = {
  floor : float;
  come : float;
  slope : float;
  passed : strip list;  (** the nearest strips first *)
}

let near_strips s ~within strips =
  List.filter
    (fun o -> Float.abs (o.far -. s.far) < (within +. half) *. strip)
    strips

let expected w s = w.floor +. (w.slope *. (s.far -. w.come))

let least_high ~none = function
  | [] -> none
  | first :: rest ->
      List.fold_left (fun h o -> Float.min h o.high) first.high rest

let stands_up w s beyond =
  let on = near_strips s ~within:on_the_same beyond in
  let top = List.fold_left (fun h o -> Float.max h o.high) s.high on in
  let before =
    near_strips s ~within:on_the_same w.passed |> least_high ~none:w.floor
  in
  let after = near_strips s ~within:on_the_floor_after beyond in
  let floor_after = Middle_value.median (List.map (fun o -> o.low) after) in
  let step = Float.max strip (Float.min (s.far -. w.come) close_by) in
  s.high -. w.floor > (runnable.up *. step) +. runnable.slack
  && top -. expected w s > rock.tall *. (1. +. (rock.growth *. s.far))
  && top -. before > rock.upright
  && not
       (Option.fold ~none:false
          ~some:(fun low -> low -. expected w s < rock.gone_again)
          floor_after)

let falls_away w s =
  let gone = s.far -. w.come in
  let halfway = w.floor +. (w.slope *. gone /. 2.) in
  halfway -. s.low > (runnable.down *. gone) +. runnable.slack

let stops w s beyond =
  let half = strip /. 2. in
  if stands_up w s beyond then
    Some (Blocked, Float.max nearest_stop (s.far -. half))
  else if w.come <= close_by then None
  else if falls_away w s then Some (Drop, w.come +. half)
  else if s.low < -.floor_end.sunk then Some (Drop, s.far -. half)
  else if s.far -. w.come > floor_end.hole +. (floor_end.growth *. w.come) then
    Some (Edge, w.come +. half)
  else None

let most_slope = 0.6
let kept_slope = 0.6

let onto w s =
  let slope =
    if w.come = 0. then 0.
    else
      let new_slope = (s.low -. w.floor) /. (s.far -. w.come) in
      let held = Float.max (-.most_slope) (Float.min most_slope new_slope) in
      (kept_slope *. w.slope) +. ((1. -. kept_slope) *. held)
  in
  { floor = s.low; come = s.far; slope; passed = s :: w.passed }

let rec walk w = function
  | [] -> if w.come > 0. then (Clear, w.come) else (Unseen, 0.)
  | s :: beyond -> (
      match stops w s beyond with
      | Some stop -> stop
      | None -> walk (onto w s) beyond)

let straight = 15.
let first_seen_by = 3.

(* How far from the feet's height the floor may lie there, more further off. *)
type level = { near : float; growth : float }

let level = { near = 0.12; growth = 0.25 }
let thickest = 0.3

(* Right ahead the player's body hides the near floor: the walk starts behind it,
   where the floor lies about as high as the feet. *)
let from_behind_player ~turn s beyond =
  if
    Float.abs turn > straight
    || s.far > first_seen_by
    || Float.abs s.low > level.near +. (level.growth *. s.far)
  then (Unseen, 0.)
  else if s.high -. s.low > (thickest *. runnable.up) +. runnable.slack then
    (Blocked, s.far -. (strip /. 2.))
  else walk { floor = s.low; come = s.far; slope = 0.; passed = [ s ] } beyond

let along points ~turn ~half =
  let found, at =
    match strips_of points ~turn ~half with
    | s :: beyond when s.far > first_strip -> from_behind_player ~turn s beyond
    | strips -> walk { floor = 0.; come = 0.; slope = 0.; passed = [] } strips
  in
  { turn; found; at }

(* Half of a way's width in degrees; wider where the body hides much of it. *)
type width = { usual : float; wide : float; behind_body : float }

let width = { usual = 3.5; wide = 9.; behind_body = 10. }
let apart = 5.
let widest = 60.

let turns =
  let each_side = int_of_float (widest /. apart) in
  List.init ((2 * each_side) + 1) (fun i -> (float_of_int i *. apart) -. widest)

let read points =
  let points =
    List.filter
      (fun (p : Ground_points.point) ->
        p.ahead > body.behind && not (of_player p))
      points
    |> Shared_rise.taken_out |> List.map polar
  in
  List.map
    (fun turn ->
      let way = along points ~turn ~half:width.usual in
      if way.found = Unseen && Float.abs turn <= width.behind_body then
        along points ~turn ~half:width.wide
      else way)
    turns
