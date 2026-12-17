open Sim_geometry
include Sim_actors

type nonrec vec = vec = { x : float; y : float }

let distance = distance
let radians = radians

type hazard_kind = Rock | Drop | Wall
type hazard = { id : string; what : hazard_kind; points : vec list }

type camera = {
  focal : float;
  behind : float;
  pitch_deg : float;
  feet_row : float;
  turn_deg_per_ms : float;
  press_dead_ms : float;
  tap_spread : float;
}

let fitted =
  {
    focal = Sv_rules.Camera_focal.full_hd_px;
    behind = Sv_walk.Overworld_camera.fit.behind;
    pitch_deg = Sv_walk.Overworld_camera.fit.pitch_deg;
    feet_row = 870.;
    turn_deg_per_ms = 0.092;
    press_dead_ms = 60.;
    tap_spread = 0.;
  }

let measured =
  {
    fitted with
    turn_deg_per_ms = Sv_rules.Camera_turn.deg_per_ms;
    press_dead_ms = 0.;
    tap_spread = 0.02;
  }

type t = {
  mutable t_ms : float;
  mutable player : vec;
  mutable camera : float;
  mutable turn_gain : float;
  mutable moving : float;
  mutable fell : string option;
  mutable wedged_ms : float;
  mutable friend_ms : float;
  mutable trace : vec list;
  speed : float;
  cam : camera;
  tilt : vec;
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
    turn_gain = 1.;
    moving = camera;
    fell = None;
    wedged_ms = 0.;
    friend_ms = 0.;
    trace = [];
    speed;
    cam;
    tilt;
    things;
    hazards;
    herd_colour;
    rng;
  }

let camera_yaw w ~dead_ms : Sv_rules.camera_yaw =
  let rate = w.cam.turn_deg_per_ms in
  { standing = rate; running = rate; dead_ms }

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

let friend_reach = 0.3
let half = 0.5

let trailing t =
  match t.motion with Trail _ -> t.kind = Companion | _ -> false

(* The trailing friend a step to [next] runs into, if any. *)
let friend_in_way w ~from next =
  List.find_opt
    (fun t ->
      trailing t && t.awake
      && distance next t.at < friend_reach
      && distance next t.at < distance from t.at)
    w.things

(* Into a friend the player slides round it: the step's part toward its centre
   taken away. *)
let round_friend w ~from next (t : thing) ~dt_ms =
  let toward = sub t.at from in
  let n = norm toward in
  let step = sub next from in
  let slid =
    if n <= 0. then from
    else
      let u = scale (1. /. n) toward in
      let into = (step.x *. u.x) +. (step.y *. u.y) in
      add from (sub step (scale (Float.max 0. into) u))
  in
  if
    distance slid t.at >= distance from t.at
    && Option.is_none (friend_in_way w ~from slid)
    && free w ~from slid
  then w.player <- slid;
  if distance w.player from < half *. norm step then
    w.friend_ms <- w.friend_ms +. dt_ms

(* Against a rock or a wall the player slides along it, as in the game; the
   time in touch is counted. *)
let slide w ~from next ~dt_ms =
  if free w ~from next then w.player <- next
  else (
    w.wedged_ms <- w.wedged_ms +. dt_ms;
    let slides = [ { next with y = from.y }; { next with x = from.x } ] in
    match List.find_opt (free w ~from) slides with
    | Some p -> w.player <- p
    | None -> ())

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
    | None -> (
        match friend_in_way w ~from next with
        | Some t when free w ~from next -> round_friend w ~from next t ~dt_ms
        | _ -> slide w ~from next ~dt_ms))

let asking w thing = Sim_actors.asking ~t_ms:w.t_ms thing

let step w ~left ~right:(rx, _) ~dt_ms =
  w.t_ms <- w.t_ms +. dt_ms;
  w.camera <- w.camera +. (rx *. w.cam.turn_deg_per_ms *. w.turn_gain *. dt_ms);
  move_player w ~left ~dt_ms;
  w.trace <- w.player :: w.trace;
  List.iter
    (Sim_actors.move ~t_ms:w.t_ms ~player:w.player ~moving:w.moving
       ~trace:w.trace ~dt_ms)
    w.things

let touch = 0.35

let touching w =
  List.find_opt
    (fun t ->
      wild t && w.t_ms >= t.calm_until && distance t.at w.player <= touch)
    w.things
