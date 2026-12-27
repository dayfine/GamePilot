(* A walk that runs on as the dodge asks, its place counted from its sticks; the
   things seen are made up, on the ground from the player. *)
module Line = Sv_avoid.Line_place
module Planned = Sv_avoid.Planned_dodge
module Pose = Sv_motion.Walk_pose
module Path = Sv_motion.Recorded_path

let nothing : Sv_avoid.Things_seen.t =
  { pokemon = []; certain = []; doubtful = []; alert = None; sides = None }

let place (ahead, side) : Sv_avoid.Things_seen.place = { ahead; side }
let step_ms = 100.

type run = {
  walk : Line.t;
  plan : Planned.t;
  at_ms : float;
  turns : float list;  (** latest first *)
  dodged : float list;  (** those of [turns] made from a Pokémon *)
}

let free_by ?left ?right () : Planned.ground =
  { room = { left_room = left; right_room = right }; rocks = []; known = [] }

let wide = free_by ~left:2. ~right:2. ()

let start walk =
  {
    walk;
    plan = Planned.start Sv_motion.Loop_delays.on_console;
    at_ms = 0.;
    turns = [];
    dodged = [];
  }

(* One picture, then [ms] of running as it asks. *)
let look ?(ms = step_ms) ?(stick = (0., 1.)) ?(ground = wide) run things =
  let t_ms = run.at_ms in
  let held = match run.turns with deg :: _ -> deg | [] -> 0. in
  let plan =
    Planned.seen run.plan ~ground ~walk:run.walk ~t_ms ~stick ~held things
  in
  let dodge = Planned.turn plan ~ground ~walk:run.walk ~t_ms in
  let deg =
    Option.value dodge ~default:(Planned.own_turn plan ~ground ~walk:run.walk)
  in
  let walk = Line.moved ~stick run.walk ~dt_ms:ms ~deg in
  {
    walk;
    plan = Planned.moved plan ~walk ~dt_ms:ms;
    at_ms = t_ms +. ms;
    turns = deg :: run.turns;
    dodged = Option.to_list dodge @ run.dodged;
  }

let picture ?ms ?ground run places =
  look ?ms ?ground run { nothing with pokemon = List.map place places }

let look_ms = 33.

(* A look at one that stands [ahead] and [side] of the player, read at less than
   half as far and never twice alike; then where it stands from there. *)
let too_near (run, (ahead, side)) i =
  let share = 0.4 +. (0.06 *. sin (float_of_int i /. 3.)) in
  let read = if ahead > 0. then [ (share *. ahead, share *. side) ] else [] in
  let run = picture ~ms:look_ms run read in
  let a = Sv_avoid.Overworld_camera.radians (List.hd run.turns)
  and ran = look_ms /. 1000. in
  (run, (ahead -. (ran *. cos a), side -. (ran *. sin a)))

(* The widest turn made from a Pokémon. *)
let widest_dodge run =
  List.fold_left Float.max 0. (List.map Float.abs run.dodged)

(* A line that leads to the right of its plane's own way, the player on it. *)
let line_to_the_right =
  Line.moved
    (Line.on_path (Path.of_points [ (0., 0.); (0., 30.) ]))
    ~camera_turn:90. ~dt_ms:0. ~deg:0.
