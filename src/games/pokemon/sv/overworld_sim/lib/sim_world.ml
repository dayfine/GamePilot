open Sim_geometry
include Sim_actors

type nonrec vec = vec = { x : float; y : float }

let distance = distance
let radians = radians

type hazard_kind = Rock | Drop | Wall
type hazard = { id : string; what : hazard_kind; points : vec list }
type surface = Open | Solid | Over_an_edge

type t = {
  mutable t_ms : float;
  mutable player : vec;
  mutable camera : Sim_camera.t;
  mutable moving : float;
  mutable moved_ms : float;
  mutable fell : string option;
  mutable wedged_ms : float;
  mutable friend_ms : float;
  mutable trace : (float * vec) list;
  speed : float;
  things : thing list;
  hazards : hazard list;
  surface : vec -> surface;
  rng : Random.State.t;
}

let usual_tilt = 24.

let make ?(speed = 1.) ?(tilt = usual_tilt) ?(rng = Random.State.make [| 0 |])
    ?(hazards = []) ?(surface = fun _ -> Open) things =
  {
    t_ms = 0.;
    player = { x = 0.; y = 0. };
    camera = { heading = 0.; tilt };
    moving = 0.;
    moved_ms = 0.;
    fell = None;
    wedged_ms = 0.;
    friend_ms = 0.;
    trace = [];
    speed;
    things;
    hazards;
    surface;
    rng;
  }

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
  w.surface next = Open
  && List.for_all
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

(* The turns tried off solid ground, whose side may face any way: a little, half
   and most of the way to a right angle, to either side. *)
let glancing_deg = 20.
let half_way_deg = 45.
let steepest_deg = 65.

let turns_off =
  List.concat_map
    (fun deg -> [ deg; -.deg ])
    [ glancing_deg; half_way_deg; steepest_deg ]

let along_it w ~from next =
  if w.surface next = Solid then
    let step = sub next from in
    let turned deg =
      let far = norm step *. cos (radians deg) in
      add from (scale far (dir (heading_of step +. deg)))
    in
    List.map turned turns_off
  else [ { next with y = from.y }; { next with x = from.x } ]

(* Against a rock or a wall the player slides along it, as in the game; the
   time in touch is counted. *)
let slide w ~from next ~dt_ms =
  if free w ~from next then w.player <- next
  else (
    w.wedged_ms <- w.wedged_ms +. dt_ms;
    match List.find_opt (free w ~from) (along_it w ~from next) with
    | Some p -> w.player <- p
    | None -> ())

let pushed (x, y) = Float.hypot x y >= still
let way ~heading (x, y) = heading +. heading_of { x; y }

let run ~heading ~left:(x, y) ~dt_ms =
  if pushed (x, y) then
    let far = Float.min 1. (Float.hypot x y) *. dt_ms /. ms_per_s in
    scale far (dir (way ~heading (x, y)))
  else { x = 0.; y = 0. }

let onto w ~from next ~dt_ms =
  match (meets w ~from next Drop, friend_in_way w ~from next) with
  | Some h, _ -> w.fell <- Some h.id
  | None, _ when w.surface next = Over_an_edge -> w.fell <- Some "an edge"
  | None, Some t when free w ~from next -> round_friend w ~from next t ~dt_ms
  | None, _ -> slide w ~from next ~dt_ms

(* Of a step's run this much at least is getting on. *)
let gets_on = 0.1

let move_player w ~left ~dt_ms =
  if pushed left && Option.is_none w.fell then (
    let from = w.player and heading = w.camera.heading in
    let step = scale w.speed (run ~heading ~left ~dt_ms) in
    w.moving <- way ~heading left;
    onto w ~from (add from step) ~dt_ms;
    let gone = distance from w.player in
    if gone > 0. && gone >= gets_on *. norm step then w.moved_ms <- w.t_ms)

let asking w thing = Sim_actors.asking ~t_ms:w.t_ms thing

let hold w ~right ~dt_ms =
  w.t_ms <- w.t_ms +. dt_ms;
  w.camera <- Sim_camera.after w.camera ~right ~dt_ms

let step w ~left ~right ~dt_ms =
  hold w ~right ~dt_ms;
  move_player w ~left ~dt_ms;
  w.trace <- (w.t_ms, w.player) :: w.trace;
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
