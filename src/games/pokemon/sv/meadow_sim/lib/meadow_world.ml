type vec = { x : float; y : float }

let half_turn = 180.
let radians deg = deg *. Float.pi /. half_turn
let degrees rad = rad *. half_turn /. Float.pi
let dir heading = { x = sin (radians heading); y = cos (radians heading) }
let add a b = { x = a.x +. b.x; y = a.y +. b.y }
let sub a b = { x = a.x -. b.x; y = a.y -. b.y }
let scale k a = { x = k *. a.x; y = k *. a.y }
let dot a b = (a.x *. b.x) +. (a.y *. b.y)
let norm a = Float.hypot a.x a.y
let heading_of v = degrees (Float.atan2 v.x v.y)
let distance a b = norm (sub a b)

type kind = Herd | Pale | Companion | Item
type size = { tall : float; wide : float; base : float }

(* Sizes in seconds of running, from run frames: the player is 0.43 tall; a
   Girafarig beside the player 280 to 370 pixels; a friend's pack 30 to 60. *)
let size = function
  | Herd -> { tall = 0.3; wide = 0.2; base = 0. }
  | Pale -> { tall = 0.25; wide = 0.3; base = 0.4 }
  | Companion -> { tall = 0.08; wide = 0.15; base = 0. }
  | Item -> { tall = 0.15; wide = 0.07; base = 0. }

type notice = {
  range : float;
  half_cone : float;
  charge_speed : float;
  charge_ms : float;
}

type motion =
  | Stand
  | Walk of { heading : float; speed : float; wakes_within : float }
  | Follow of { ahead : float; side : float }
  | Charge of { until_ms : float; speed : float }

type thing = {
  name : string;
  kind : kind;
  mutable at : vec;
  mutable facing : float;
  mutable motion : motion;
  notice : notice option;
  mutable noticed_at : float option;
  mutable calm_until : float;
  mutable awake : bool;
}

let thing ?notice ?(facing = 0.) ?(motion = Stand) name kind at =
  {
    name;
    kind;
    at;
    facing;
    motion;
    notice;
    noticed_at = None;
    calm_until = 0.;
    awake = false;
  }

type hazard_kind = Rock | Drop | Wall
type hazard = { id : string; what : hazard_kind; points : vec list }

type camera = {
  focal : float;
  behind : float;
  pitch_deg : float;
  feet_row : float;
  turn_deg_per_ms : float;
}

let fitted =
  {
    focal = 1400.;
    behind = 1.9;
    pitch_deg = 16.;
    feet_row = 870.;
    turn_deg_per_ms = 0.092;
  }

type t = {
  mutable t_ms : float;
  mutable player : vec;
  mutable camera : float;
  mutable moving : float;
  mutable fell : string option;
  mutable wedged_ms : float;
  mutable trace : vec list;
  speed : float;
  cam : camera;
  tilt : vec;  (** the ground's rise for each second of running east, north *)
  things : thing list;
  hazards : hazard list;
  herd_colour : kind -> float;
  rng : Random.State.t;
}

let make ?(cam = fitted) ?(speed = 1.) ?(camera = 0.)
    ?(tilt = { x = 0.; y = 0. }) ~herd_colour ~rng ~hazards things =
  {
    t_ms = 0.;
    player = { x = 0.; y = 0. };
    camera;
    moving = camera;
    fell = None;
    wedged_ms = 0.;
    trace = [];
    speed;
    cam;
    tilt;
    things;
    hazards;
    herd_colour;
    rng;
  }

(* Whether segments a-b and c-d cross. *)
let crosses a b c d =
  let side p q r =
    ((q.x -. p.x) *. (r.y -. p.y)) -. ((q.y -. p.y) *. (r.x -. p.x))
  in
  let d1 = side c d a and d2 = side c d b in
  let d3 = side a b c and d4 = side a b d in
  d1 *. d2 < 0. && d3 *. d4 < 0.

let rec edges = function
  | a :: (b :: _ as rest) -> (a, b) :: edges rest
  | _ -> []

let crosses_line a b points =
  List.exists (fun (c, d) -> crosses a b c d) (edges points)

(* Ray casting: a ring's first point is repeated as its last. *)
let inside p points =
  List.fold_left
    (fun odd (a, b) ->
      if
        a.y > p.y <> (b.y > p.y)
        && p.x < ((b.x -. a.x) *. (p.y -. a.y) /. (b.y -. a.y)) +. a.x
      then not odd
      else odd)
    false (edges points)

let still = 0.2
let ms_per_s = 1000.

(* The hazard a step from [from] to [next] meets, a drop before a rock. *)
let meets w ~from next what =
  List.find_opt
    (fun h ->
      h.what = what
      &&
      match what with
      | Rock -> inside next h.points
      | Drop | Wall -> crosses_line from next h.points)
    w.hazards

let free w ~from next =
  List.for_all
    (fun what -> Option.is_none (meets w ~from next what))
    [ Drop; Rock; Wall ]

(* Against a rock or a wall the player slides along it, as in the game; the
   time in touch is counted. *)
let move_player w ~left:(lx, ly) ~dt_ms =
  let tilt = Float.hypot lx ly in
  if tilt >= still && Option.is_none w.fell then (
    let heading = w.camera +. heading_of { x = lx; y = ly } in
    let run = Float.min 1. tilt *. w.speed *. dt_ms /. ms_per_s in
    let from = w.player in
    let next = add from (scale run (dir heading)) in
    w.moving <- heading;
    match meets w ~from next Drop with
    | Some h -> w.fell <- Some h.id
    | None ->
        if free w ~from next then w.player <- next
        else (
          w.wedged_ms <- w.wedged_ms +. dt_ms;
          let slides = [ { next with y = from.y }; { next with x = from.x } ] in
          match List.find_opt (free w ~from) slides with
          | Some p -> w.player <- p
          | None -> ()))

let follower_speed = 1.2
let alert_ms = 700.
let charge_after_ms = 700.

let toward thing target ~speed ~dt_ms =
  let gap = sub target thing.at in
  let reach = speed *. dt_ms /. ms_per_s in
  if norm gap <= reach then thing.at <- target
  else (
    thing.facing <- heading_of gap;
    thing.at <- add thing.at (scale (reach /. norm gap) gap))

let angle_between a b =
  let d = Float.rem (a -. b) (2. *. half_turn) in
  Float.abs
    (if d > half_turn then d -. (2. *. half_turn)
     else if d < -.half_turn then d +. (2. *. half_turn)
     else d)

let notices w thing =
  match (thing.notice, thing.noticed_at) with
  | Some n, None ->
      let gap = sub w.player thing.at in
      if
        norm gap <= n.range
        && angle_between thing.facing (heading_of gap) <= n.half_cone
      then thing.noticed_at <- Some w.t_ms
  | _ -> ()

let charges w thing =
  match (thing.notice, thing.noticed_at, thing.motion) with
  | Some n, Some at, (Stand | Walk _) when w.t_ms >= at +. charge_after_ms ->
      thing.motion <-
        Charge { until_ms = w.t_ms +. n.charge_ms; speed = n.charge_speed }
  | _ -> ()

let move_thing w ~dt_ms thing =
  notices w thing;
  charges w thing;
  match thing.motion with
  | Stand -> ()
  | Walk { heading; speed; wakes_within } ->
      if distance thing.at w.player <= wakes_within then thing.awake <- true;
      if thing.awake then (
        thing.facing <- heading;
        thing.at <-
          add thing.at (scale (speed *. dt_ms /. ms_per_s) (dir heading)))
  | Follow { ahead; side } ->
      let slot =
        add w.player
          (add
             (scale ahead (dir w.moving))
             (scale side (dir (w.moving +. 90.))))
      in
      toward thing slot ~speed:follower_speed ~dt_ms
  | Charge { until_ms; speed } ->
      if w.t_ms >= until_ms then thing.motion <- Stand
      else toward thing w.player ~speed ~dt_ms

let step w ~left ~right:(rx, _) ~dt_ms =
  w.t_ms <- w.t_ms +. dt_ms;
  w.camera <- w.camera +. (rx *. w.cam.turn_deg_per_ms *. dt_ms);
  move_player w ~left ~dt_ms;
  w.trace <- w.player :: w.trace;
  List.iter (move_thing w ~dt_ms) w.things

let wild thing = match thing.kind with Herd | Pale -> true | _ -> false
let touch = 0.35

let touching w =
  List.find_opt
    (fun t ->
      wild t && w.t_ms >= t.calm_until && distance t.at w.player <= touch)
    w.things

(* Where a thing stands from the player, along and to the right of the camera's
   view. *)
let from_player w at =
  let gap = sub at w.player in
  (dot gap (dir w.camera), dot gap (dir (w.camera +. 90.)))

let centre_x = 960.
let centre_y = 540.
let frame_w = 1920.
let frame_h = 1080.
let min_depth = 0.25

(* The pixel of a point [up] above the ground at ([ahead], [side]). *)
let pixel w ~ahead ~side ~up =
  let c = w.cam in
  let p = radians c.pitch_deg in
  let height =
    c.behind *. tan (p +. atan ((c.feet_row -. centre_y) /. c.focal))
  in
  let far = ahead +. c.behind and drop = height -. up in
  let depth = (far *. cos p) +. (drop *. sin p) in
  if depth < min_depth then None
  else
    let down = (drop *. cos p) -. (far *. sin p) in
    Some
      ( centre_x +. (c.focal *. side /. depth),
        centre_y +. (c.focal *. down /. depth),
        depth )

type box = { x : float; y : float; w : float; h : float }

let min_side_px = 3.

let box_of w thing =
  let ahead, side = from_player w thing.at and s = size thing.kind in
  (* The camera rides level with the player, whatever the ground does. *)
  let base = s.base +. dot (sub thing.at w.player) w.tilt in
  match
    (pixel w ~ahead ~side ~up:base, pixel w ~ahead ~side ~up:(base +. s.tall))
  with
  | Some (u, bottom, depth), Some (_, top, _) ->
      let half = w.cam.focal *. s.wide /. 2. /. depth in
      let x0 = Float.max 0. (u -. half)
      and x1 = Float.min frame_w (u +. half) in
      let y0 = Float.max 0. top and y1 = Float.min frame_h bottom in
      if x1 -. x0 < min_side_px || y1 -. y0 < min_side_px then None
      else Some { x = x0; y = y0; w = x1 -. x0; h = y1 -. y0 }
  | _ -> None

let fill = 0.35
let min_area = 100.
let grass_ring = 0.8

let blob (b : box) : Wire.Blob_find.blob =
  {
    filter = 0;
    x = b.x;
    y = b.y;
    w = b.w;
    h = b.h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = Some grass_ring;
  }

let herd_blobs w =
  List.filter_map
    (fun thing ->
      match box_of w thing with
      | Some b
        when b.w *. b.h *. fill >= min_area
             && Random.State.float w.rng 1. < w.herd_colour thing.kind ->
          Some (thing, blob b)
      | _ -> None)
    w.things

let mark_px = { x = 8.; y = 60.; w = 16.; h = 60. }
let mark_above = 0.15

let marks w : Sv_readers.Alert_mark.mark list =
  List.filter_map
    (fun thing ->
      match thing.noticed_at with
      | Some at when w.t_ms < at +. alert_ms -> (
          let ahead, side = from_player w thing.at and s = size thing.kind in
          match pixel w ~ahead ~side ~up:(s.base +. s.tall +. mark_above) with
          | Some (u, v, _)
            when u -. mark_px.x >= 0.
                 && u +. mark_px.x <= frame_w
                 && v -. mark_px.y >= 0.
                 && v <= frame_h ->
              Some
                ({
                   x = u -. mark_px.x;
                   y = v -. mark_px.y;
                   w = mark_px.w;
                   h = mark_px.h;
                   solid = 0.8;
                   ring = 0.8;
                 }
                  : Sv_readers.Alert_mark.mark)
          | _ -> None)
      | _ -> None)
    w.things
