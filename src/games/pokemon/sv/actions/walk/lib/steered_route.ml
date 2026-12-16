module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

type walk = {
  map : Map_walk.game_steps;
  rider : Steer_ride.rider;
  name : string;
  by : Stick_walk.Move_method.t;
  confirm : string list;
  aim : string list;
  physics : Stick_walk.Move_physics.t;
  steady : Steady_ride.points option;
}

let log w line = w.map.log ("SV " ^ w.name ^ ": " ^ line)

let reads w : Walk_reads.game_steps =
  {
    read_position = w.map.read_position;
    read_on_map = w.map.read_on_map;
    wait_ms = w.map.wait_ms;
    log = log w;
  }

let steady_names w = match w.steady with Some s -> s.names | None -> []
let is_steady w (p : Leg.waypoint) = List.mem p.name (steady_names w)
let is_aim w (p : Leg.waypoint) = List.mem p.name w.aim

let max_tries w p =
  if is_aim w p then Aim_leg.max_tries else Map_walk.max_resumes

let aim_game_steps w : Aim_leg.game_steps =
  {
    face = (fun ~heading_deg -> Map_walk.face w.map ~heading_deg);
    hold_forward = w.map.walk_forward ~stick_deg:0.;
    check_interrupt = w.map.check_interrupt;
    reads = reads w;
  }

let aim_leg w ~prev (p : Leg.waypoint) ~last : Aim_leg.leg =
  { walk = w.name; point = p; prev; confirm = List.mem p.name w.confirm; last }

(* The points up to the first confirm one (it included) or before the first
   steady or aim one, and the rest: a ride stops at a confirm point to check
   it, rides a steady stretch in its own holds ({!Steady_ride}) and reaches an
   aim point in its own hold. *)
let rec split_run w = function
  | [] -> ([], [])
  | p :: _ as all when is_steady w p || is_aim w p -> ([], all)
  | (p : Leg.waypoint) :: rest when List.mem p.name w.confirm -> ([ p ], rest)
  | p :: rest ->
      let run, after = split_run w rest in
      (p :: run, after)

(* The points at the head that [is] holds of, up to the first confirm one (it
   included), and the rest. *)
let rec split_head w is = function
  | (p : Leg.waypoint) :: rest when is p && List.mem p.name w.confirm ->
      ([ p ], rest)
  | p :: rest when is p ->
      let head, after = split_head w is rest in
      (p :: head, after)
  | rest -> ([], rest)

let ends_confirmed w points =
  match List.rev points with
  | (p : Leg.waypoint) :: _ -> List.mem p.name w.confirm
  | [] -> false

let rec drop n l =
  match l with _ :: rest when n > 0 -> drop (n - 1) rest | _ -> l

let rec last_pin ~prev = function
  | [] -> prev
  | [ (p : Leg.waypoint) ] -> p.pin
  | _ :: rest -> last_pin ~prev rest

(* The point steered at lies [lookahead_ms] of travel ahead on the route. *)
let lookahead_ms = 1500

(* The pursuit point: [lookahead_ms] of travel along the route from [p]'s
   foot on segment [k]. *)
let pursuit r ~physics k p =
  Route_course.ahead r k p
    ~ahead_px:(Dead_reckoning.hold_px physics ~hold_ms:lookahead_ms)

(* The ride along the route from [from]: from its nearest segment, each
   read's pursuit point until past the last point. *)
let course ~physics ~prev ~from waypoints : Steer_ride.course =
  let r = Route_course.make ~physics ~prev waypoints in
  let start = Route_course.nearest_segment r from in
  let steer_at ~passed:k p =
    let k = Route_course.passed r k p in
    if k >= Route_course.points r then None else Some (k, pursuit r ~physics k p)
  in
  { start; length_px = Route_course.length_px r start from; steer_at }

let start_heading ~physics ~prev ~from waypoints =
  let r = Route_course.make ~physics ~prev waypoints in
  Leg.bearing from
    (pursuit r ~physics (Route_course.nearest_segment r from) from)

let dashing w ~(course : Steer_ride.course) =
  w.by = Stick_walk.Move_method.Ride_dash
  ||
  match w.rider.dash_from_px with
  | Some d -> course.length_px >= d
  | None -> false

(* The held walk ({!Map_walk}) to the next point, then the ride goes on. *)
let held w ~from ~prev points =
  match points with
  | [] -> Ok (from, false, 0)
  | (p : Leg.waypoint) :: _ ->
      let* pos, stopped, reckoned =
        Map_walk.walk_waypoints ~confirm:w.confirm w.map ~name:w.name w.physics
          ~from ~prev:(Some prev) [ p ]
      in
      Ok (Option.join pos, stopped, reckoned)

let pin_before ~prev run passed =
  if passed = 0 then prev
  else last_pin ~prev (List.filteri (fun i _ -> i < passed) run)

let rec go w ~prev ~pos ~resumes points =
  match (points, pos, w.steady) with
  | [], _, _ -> Ok (Some pos, false, 0)
  | p :: rest, _, _ when is_aim w p -> aim w ~prev ~pos ~resumes p rest
  | p :: _, _, Some steady when is_steady w p ->
      ride_steady w steady ~prev ~pos ~resumes points
  | (p : Leg.waypoint) :: rest, None, _ -> (
      let* pos, stopped, reckoned = held w ~from:None ~prev points in
      match (stopped, rest) with
      | true, _ | _, [] -> Ok (Some pos, stopped, reckoned)
      | false, _ -> go w ~prev:p.pin ~pos ~resumes rest)
  | _, Some from, _ ->
      let run, rest = split_run w points in
      let dash =
        dashing w ~course:(course ~physics:w.physics ~prev ~from run)
      in
      let physics = if dash then Map_walk.dash_physics else w.physics in
      (* Its pursuit point [lookahead_ms] ahead at the speed it rides. *)
      let course = course ~physics ~prev ~from run in
      let heading = start_heading ~physics ~prev ~from run in
      let* () =
        if Steer_ride.needs_turn w.rider.steps ~heading then
          Map_walk.face w.map ~heading_deg:heading
        else Ok ()
      in
      let* ending = Steer_ride.ride w.rider.steps ~physics ~dash ~from course in
      after_ride w ~prev ~physics ~resumes run rest ending

and after_ride w ~prev ~physics ~resumes run rest = function
  | Steer_ride.Arrived p -> settle w ~prev ~resumes run rest p
  | Interrupted { at; passed } ->
      let prev = pin_before ~prev run passed in
      resume w ~prev ~resumes at (drop passed run @ rest)
  | Lost { from; heading; ridden_ms; passed } -> (
      let prev = pin_before ~prev run passed in
      let points = drop passed run @ rest in
      let* pos, _ =
        Dead_reckoning.read_or_reckon (reads w) physics ~from:(Some from)
          ~heading ~hold_ms:ridden_ms ~reckoned:0
      in
      match points with
      | p :: _ when is_steady w p -> go w ~prev ~pos ~resumes points
      | _ -> held_on w ~prev ~pos ~resumes points)

(* The held walk to the next point, then the route goes on. A held walk to
   the last point ends the route with its estimates kept, so an arrival no
   read confirms fails at the walk's end ({!Arrival_check.at_walk_end}). *)
and held_on w ~prev ~pos ~resumes points =
  let* pos, stopped, reckoned = held w ~from:pos ~prev points in
  match (stopped, points) with
  | true, _ | _, ([] | [ _ ]) -> Ok (Some pos, stopped, reckoned)
  | false, (p : Leg.waypoint) :: rest -> go w ~prev:p.pin ~pos ~resumes rest

(* A steady stretch ({!Steady_ride}), its last point settled held when it is
   a confirm one. *)
and ride_steady w (steady : Steady_ride.points) ~prev ~pos ~resumes points =
  let stretch, rest = split_head w (is_steady w) points in
  let from = Option.value pos ~default:prev in
  let* at, stopped =
    Steady_ride.ride w.map steady.steps ~name:w.name ~prev ~from stretch
  in
  if stopped then Ok (Some (Some at), true, 0)
  else if ends_confirmed w stretch then settle w ~prev ~resumes stretch rest at
  else go w ~prev:(last_pin ~prev stretch) ~pos:(Some at) ~resumes rest

(* An aim point ({!Aim_leg}), or a run of them in one hold ({!Aim_run}) up to
   its first confirm one. *)
and aim w ~prev ~pos ~resumes (p : Leg.waypoint) rest =
  let from = Option.value pos ~default:prev in
  match split_head w (is_aim w) (p :: rest) with
  | first :: (_ :: _ as more), after ->
      aim_run w ~prev ~from ~resumes first more after
  | _ ->
      let leg = aim_leg w ~prev p ~last:(rest = []) in
      let* outcome =
        Aim_leg.ride (aim_game_steps w) w.physics leg ~from ~tries:resumes
      in
      after_aim w ~prev p rest outcome

(* The route goes on from where an aim leg arrived, never back to the pin,
   with the next leg's count of tries afresh. A hold that was cut resumes as
   any other ({!interrupted}), the leg's tries kept. *)
and after_aim w ~prev (p : Leg.waypoint) rest = function
  | Aim_leg.Arrived at -> go w ~prev:p.pin ~pos:(Some at) ~resumes:0 rest
  | Cut { at; interrupt; tries } ->
      interrupted w ~prev ~resumes:tries at (p :: rest) interrupt

(* A run held in full ends as its last point's leg does: read when it is a
   confirm one. A run that was cut resumes from the leg it was cut on. *)
and aim_run w ~prev ~from ~resumes first more rest =
  let aim = aim_game_steps w in
  let dash = w.by = Stick_walk.Move_method.Ride_dash in
  let* ending =
    Aim_run.ride
      { aim; ride = w.rider.steps }
      w.physics ~dash ~prev ~from first more
  in
  match ending with
  | Rode { last; from } ->
      let leg = aim_leg w ~prev:from last ~last:(rest = []) in
      let* outcome =
        Aim_leg.after_hold aim w.physics leg ~from ~at:last.pin ~tries:resumes
      in
      after_aim w ~prev:from last rest outcome
  | Cut { at; prev; left; interrupt } ->
      interrupted w ~prev ~resumes at (left @ rest) interrupt

(* The run's last point settled held: its arrival check or confirm. *)
and settle w ~prev ~resumes run rest p =
  let before = List.filteri (fun i _ -> i < List.length run - 1) run in
  let prev = last_pin ~prev before in
  let last = drop (List.length run - 1) run in
  let* pos, stopped, reckoned = held w ~from:(Some p) ~prev last in
  if stopped || rest = [] then Ok (Some pos, stopped, reckoned)
  else go w ~prev:(last_pin ~prev last) ~pos ~resumes rest

(* After the overworld went: a talk or a battle ends the walk; after a wild
   battle the ride resumes from the route's nearest segment. *)
and resume w ~prev ~resumes at points =
  let* intr = w.map.check_interrupt () in
  interrupted w ~prev ~resumes at points intr

and interrupted w ~prev ~resumes at points intr =
  match (intr, points) with
  | (Talk_started | Battle_started), _ -> Ok (Some (Some at), true, 0)
  | _, [] -> Ok (Some (Some at), false, 0)
  | _, p :: _ when resumes >= max_tries w p ->
      Error (Map_walk_failure.interrupted ~name:w.name p ~resumes)
  (* An aim leg has no minimap to trust (a cave): the map is read. *)
  | Battle_over, p :: rest when is_aim w p ->
      let leg = aim_leg w ~prev p ~last:(rest = []) in
      let* pos = Aim_leg.after_battle (aim_game_steps w) leg ~at in
      go w ~prev ~pos:(Some pos) ~resumes:(resumes + 1) points
  | Battle_over, _ ->
      let* pos, _ =
        Dead_reckoning.after_battle (reads w) w.physics ~from:(Some at)
          ~heading:0. ~hold_ms:0 ~reckoned:0
      in
      go w ~prev ~pos ~resumes:(resumes + 1) points
  | Continue, _ -> go w ~prev ~pos:(Some at) ~resumes:(resumes + 1) points

(* The walk's first read: the plan's start, else read near the first point. *)
let first_read w ~start ~unread (p : Leg.waypoint) =
  match start with
  | Some s -> Walk_reads.start_at ~unread (reads w) s
  | None -> Walk_reads.start_read (reads w) p ~last:None

let walk w ~start ~unread waypoints =
  match waypoints with
  | [] -> Ok (None, false, 0)
  | (p : Leg.waypoint) :: _ ->
      let* first = first_read w ~start ~unread p in
      go w
        ~prev:(Option.value first ~default:p.pin)
        ~pos:first ~resumes:0 waypoints

let walk_route ?start ?(start_unread = false) ?ride_speed ?(confirm = [])
    ?(aim = []) ?steady map rider ~name ~by waypoints =
  let* physics = Map_walk.checked_physics by in
  let physics =
    match ride_speed with
    | Some speed -> { physics with Stick_walk.Move_physics.speed }
    | None -> physics
  in
  let* walked =
    walk
      { map; rider; name; by; confirm; aim; physics; steady }
      ~start ~unread:start_unread waypoints
  in
  Arrival_check.at_walk_end ~name waypoints walked
