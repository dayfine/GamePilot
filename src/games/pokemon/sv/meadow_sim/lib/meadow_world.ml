open Meadow_geometry

type nonrec vec = vec = { x : float; y : float }

let distance = distance
let radians = radians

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
  around : float;
  charge_speed : float;
  charge_ms : float;
}

type curious = {
  within : float;
  ask_ms : float;
  home_speed : float;
  home_ms : float;
}

type motion =
  | Stand
  | Walk of { heading : float; speed : float; wakes_within : float }
  | Follow of { ahead : float; side : float }
  | Charge of { until_ms : float; speed : float; heading : float }
  | Home of { until_ms : float; speed : float }
  | Ambush of { at_ms : float }

type thing = {
  name : string;
  kind : kind;
  mutable at : vec;
  mutable facing : float;
  mutable motion : motion;
  notice : notice option;
  mutable noticed_at : float option;
  mutable noticed_player : vec;
  mutable calm_until : float;
  mutable awake : bool;
  curious : curious option;
  mutable curious_at : float option;
  unseen_beyond : float;
}

let thing ?notice ?curious ?(facing = 0.) ?(motion = Stand)
    ?(unseen_beyond = Float.infinity) name kind at =
  {
    name;
    kind;
    at;
    facing;
    motion;
    notice;
    noticed_at = None;
    noticed_player = at;
    calm_until = 0.;
    awake = false;
    curious;
    curious_at = None;
    unseen_beyond;
  }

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
    turn_gain = 1.;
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
        norm gap <= n.around
        || norm gap <= n.range
           && angle_between thing.facing (heading_of gap) <= n.half_cone
      then (
        thing.noticed_at <- Some w.t_ms;
        thing.noticed_player <- w.player)
  | _ -> ()

let charge w thing (n : notice) =
  let heading = heading_of (sub thing.noticed_player thing.at) in
  Charge { until_ms = w.t_ms +. n.charge_ms; speed = n.charge_speed; heading }

let charges w thing =
  match (thing.notice, thing.noticed_at, thing.motion) with
  | Some n, Some at, (Stand | Walk _) when w.t_ms >= at +. charge_after_ms ->
      thing.motion <- charge w thing n
  | _ -> ()

let walk_on w ~dt_ms thing ~heading ~speed ~wakes_within =
  if distance thing.at w.player <= wakes_within then thing.awake <- true;
  if thing.awake then (
    thing.facing <- heading;
    thing.at <- add thing.at (scale (speed *. dt_ms /. ms_per_s) (dir heading)))

let follow w ~dt_ms thing ~ahead ~side =
  let slot =
    add w.player
      (add (scale ahead (dir w.moving)) (scale side (dir (right_of w.moving))))
  in
  toward thing slot ~speed:follower_speed ~dt_ms

(* A curious one shows its "?" once the player comes within its reach, and
   comes at the player when the "?" is gone. *)
let wonders w thing =
  match (thing.curious, thing.curious_at) with
  | Some c, None when distance thing.at w.player <= c.within ->
      thing.curious_at <- Some w.t_ms
  | Some c, Some at when w.t_ms >= at +. c.ask_ms && thing.motion = Stand ->
      if w.t_ms < at +. c.ask_ms +. c.home_ms then
        thing.motion <-
          Home { until_ms = at +. c.ask_ms +. c.home_ms; speed = c.home_speed }
  | _ -> ()

let asking w thing =
  match (thing.curious, thing.curious_at) with
  | Some c, Some at -> w.t_ms < at +. c.ask_ms
  | _ -> false

let move_thing w ~dt_ms thing =
  notices w thing;
  charges w thing;
  wonders w thing;
  match thing.motion with
  | Stand -> ()
  | Walk { heading; speed; wakes_within } ->
      walk_on w ~dt_ms thing ~heading ~speed ~wakes_within
  | Follow { ahead; side } -> follow w ~dt_ms thing ~ahead ~side
  | Charge { until_ms; speed; heading } ->
      if w.t_ms >= until_ms then thing.motion <- Stand
      else (
        thing.facing <- heading;
        thing.at <-
          add thing.at (scale (speed *. dt_ms /. ms_per_s) (dir heading)))
  | Home { until_ms; speed } ->
      if w.t_ms >= until_ms then thing.motion <- Stand
      else toward thing w.player ~speed ~dt_ms
  | Ambush { at_ms } ->
      if w.t_ms >= at_ms then (
        thing.at <- w.player;
        thing.motion <- Stand)

let step w ~left ~right:(rx, _) ~dt_ms =
  w.t_ms <- w.t_ms +. dt_ms;
  w.camera <- w.camera +. (rx *. w.cam.turn_deg_per_ms *. w.turn_gain *. dt_ms);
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
