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
let ms_per_s = 1000.

(* An aim point is reached within its radius, or this at least; a read that
   moved less than [aim_stuck_px] from the leg's start is a stuck ride, backed
   [aim_back_px] toward the last point; an unread leg is searched
   [aim_wide_px] around. *)
let aim_arrive_least_px = 12.

let aim_arrive_px (p : Leg.waypoint) =
  Float.max aim_arrive_least_px p.stop_radius

let aim_stuck_px = 4.
let aim_back_px = 20.
let aim_wide_px = 120.

(* A crowded cave interrupts an aim leg more often than a road. *)
let aim_max_tries = 16
let max_tries w p = if is_aim w p then aim_max_tries else Map_walk.max_resumes

(* An aim point's one straight hold: the distance to its pin at the ride's
   speed. *)
let aim_hold_ms (physics : Stick_walk.Move_physics.t) ~from (p : Leg.waypoint) =
  int_of_float (Walk_reads.distance from p.pin /. physics.speed *. ms_per_s)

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

(* The steady points at the head, up to the first confirm one (it
   included), and the rest. *)
let rec split_steady w = function
  | (p : Leg.waypoint) :: rest when is_steady w p && List.mem p.name w.confirm
    ->
      ([ p ], rest)
  | p :: rest when is_steady w p ->
      let stretch, after = split_steady w rest in
      (p :: stretch, after)
  | rest -> ([], rest)

(* The aim points at the head ridden in one hold: up to the first confirm one
   (it included), the first point that is not an aim one, or the end. *)
let rec split_aims w = function
  | (p : Leg.waypoint) :: rest when is_aim w p && List.mem p.name w.confirm ->
      ([ p ], rest)
  | p :: rest when is_aim w p ->
      let chain, after = split_aims w rest in
      (p :: chain, after)
  | rest -> ([], rest)

type chain_leg = {
  point : Leg.waypoint;
  start : Leg.point;
  heading : float;
  hold : int;
}

let chain_legs physics ~from chain =
  let leg start (q : Leg.waypoint) =
    {
      point = q;
      start;
      heading = Leg.bearing start q.pin;
      hold = aim_hold_ms physics ~from:start q;
    }
  in
  let _, legs =
    List.fold_left
      (fun (start, acc) (q : Leg.waypoint) -> (q.pin, leg start q :: acc))
      (from, []) chain
  in
  List.rev legs

(* Where a chain's hold cut at [held_ms] left the ride, and the points it had
   still to reach (the cut leg's first). *)
let rec cut_chain physics legs held_ms =
  match legs with
  | [] -> (Leg.{ x = 0.; y = 0. }, [])
  | [ l ] ->
      ( Dead_reckoning.reckon physics l.start ~heading:l.heading ~hold_ms:held_ms,
        [ l.point ] )
  | l :: rest when held_ms >= l.hold -> cut_chain physics rest (held_ms - l.hold)
  | l :: rest ->
      ( Dead_reckoning.reckon physics l.start ~heading:l.heading ~hold_ms:held_ms,
        l.point :: List.map (fun r -> r.point) rest )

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
        Map_walk.walk_waypoints ~confirm:w.confirm w.map ~name:w.name ~by:w.by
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
      match stopped with
      | true -> Ok (Some pos, true, reckoned)
      | false -> go w ~prev:p.pin ~pos ~resumes rest)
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

(* The held walk to the next point, then the route goes on. *)
and held_on w ~prev ~pos ~resumes points =
  let* pos, stopped, reckoned = held w ~from:pos ~prev points in
  match (stopped, points) with
  | true, _ | _, [] -> Ok (Some pos, stopped, reckoned)
  | false, (p : Leg.waypoint) :: rest -> go w ~prev:p.pin ~pos ~resumes rest

(* A steady stretch ({!Steady_ride}), its last point settled held when it is
   a confirm one. *)
and ride_steady w (steady : Steady_ride.points) ~prev ~pos ~resumes points =
  let stretch, rest = split_steady w points in
  let from = Option.value pos ~default:prev in
  let* at, stopped =
    Steady_ride.ride w.map steady.steps ~name:w.name ~prev ~from stretch
  in
  if stopped then Ok (Some (Some at), true, 0)
  else if ends_confirmed w stretch then settle w ~prev ~resumes stretch rest at
  else go w ~prev:(last_pin ~prev stretch) ~pos:(Some at) ~resumes rest

(* An aim point: one straight hold from where the ride is (the last read, or
   the last aim's end), no corrections. A confirm on it reads where the hold
   got to, and the route goes on from that read, never back to the pin. A
   battle that cuts the hold resumes as any other ({!resume}). *)
and aim w ~prev ~pos ~resumes (p : Leg.waypoint) rest =
  match split_aims w (p :: rest) with
  | (_ :: _ :: _ as chain), after -> aim_chain w ~prev ~pos ~resumes chain after
  | _ -> aim_one w ~prev ~pos ~resumes p rest

and aim_one w ~prev ~pos ~resumes (p : Leg.waypoint) rest =
  let from = Option.value pos ~default:prev in
  let heading = Leg.bearing from p.pin in
  let hold_ms = aim_hold_ms w.physics ~from p in
  log w
    (Printf.sprintf "%s aim from %s, heading %.1f, hold %d ms." p.name
       (Walk_reads.point_text (Some from))
       heading hold_ms);
  let* () = Map_walk.face w.map ~heading_deg:heading in
  let held_ms = w.map.walk_forward ~hold_ms in
  let at = Dead_reckoning.reckon w.physics from ~heading ~hold_ms:held_ms in
  (* A battle can start as a full hold ends (a crowded cave): it is fought
     before the confirm opens the map. *)
  let* intr = w.map.check_interrupt () in
  match intr with
  | Continue when held_ms >= hold_ms -> aimed w p rest ~prev ~resumes ~from ~at
  | _ -> interrupted w ~prev ~resumes at (p :: rest) intr

(* A run of aim points in one hold ({!Aim_chain}): the camera faces the first
   leg, each leg is the stick off it. A battle that cuts it resumes from the
   leg it cut, as {!aim_one} does. *)
and aim_chain w ~prev ~pos ~resumes chain rest =
  let from = Option.value pos ~default:prev in
  let legs = chain_legs w.physics ~from chain in
  let h0 = match legs with l :: _ -> l.heading | [] -> 0. in
  log w
    (Printf.sprintf "%s aim chain from %s, heading %.1f, holds %s ms."
       (String.concat "+" (List.map (fun (q : Leg.waypoint) -> q.name) chain))
       (Walk_reads.point_text (Some from))
       h0
       (String.concat "+" (List.map (fun l -> string_of_int l.hold) legs)));
  let* () = Map_walk.face w.map ~heading_deg:h0 in
  let* held_ms =
    Aim_chain.ride w.rider.steps
      ~dash:(w.by = Stick_walk.Move_method.Ride_dash)
      (List.map
         (fun l -> { Aim_chain.stick_deg = l.heading -. h0; hold_ms = l.hold })
         legs)
  in
  let* intr = w.map.check_interrupt () in
  let total = List.fold_left (fun t l -> t + l.hold) 0 legs in
  match (intr, List.rev legs) with
  | Continue, last :: _ when held_ms >= total ->
      aimed w last.point rest ~prev:last.start ~resumes ~from:last.start
        ~at:last.point.pin
  | _ ->
      let at, left = cut_chain w.physics legs held_ms in
      interrupted w ~prev ~resumes at (left @ rest) intr

(* An aim point reached in full: read on the map if it is a confirm. The map
   is searched from the leg's start to its point: the hold's reckoned end is
   the point itself, and a ride a rock stopped short lies between. *)
(* Each aim point reached starts its leg's count of battles afresh: a crowded
   cave interrupts a long route more often than [Map_walk.max_resumes]. *)
and aimed w (p : Leg.waypoint) rest ~prev ~resumes ~from ~at =
  if not (List.mem p.name w.confirm) then
    go w ~prev:p.pin ~pos:(Some at) ~resumes:0 rest
  else
    let* checked = aim_read w ~from ~at p in
    match checked with
    | None when rest = [] ->
        Error
          (Engine_run.Failure.cause "aim_end_unread"
             (Printf.sprintf "SV %s: %s, the route's end, was not read." w.name
                p.name))
    | None ->
        log w (p.name ^ " not read: the next leg aims from the hold's end.");
        go w ~prev:p.pin ~pos:(Some at) ~resumes:0 rest
    | Some q when Walk_reads.distance q p.pin <= aim_arrive_px p ->
        log w
          (Printf.sprintf "%s checked at %s: the next leg aims from there."
             p.name
             (Walk_reads.point_text (Some q)));
        go w ~prev:p.pin ~pos:(Some q) ~resumes:0 rest
    | Some q when resumes >= aim_max_tries ->
        Error
          (Engine_run.Failure.cause "aim_not_reached"
             (Printf.sprintf "SV %s: %s not reached in %d tries; at %s." w.name
                p.name resumes
                (Walk_reads.point_text (Some q))))
    | Some q when Walk_reads.distance q from < aim_stuck_px ->
        let* back = back_off w ~from:q ~toward:prev in
        log w
          (Printf.sprintf "%s: stuck at %s; backed toward the last point."
             p.name
             (Walk_reads.point_text (Some q)));
        go w ~prev ~pos:(Some back) ~resumes:(resumes + 1) (p :: rest)
    | Some q ->
        log w
          (Printf.sprintf "%s: at %s, %.0f px short; aiming at it again." p.name
             (Walk_reads.point_text (Some q))
             (Walk_reads.distance q p.pin));
        go w ~prev ~pos:(Some q) ~resumes:(resumes + 1) (p :: rest)

(* Where an aim leg's hold got to: read on the map along the leg, then, when
   that finds nothing (the ride went elsewhere), wide around its start. *)
and aim_read w ~from ~at:_ (p : Leg.waypoint) =
  let* near =
    Walk_reads.map_check_between (reads w) from p.pin
      ~fallback:"reading wider around the leg's start"
  in
  match near with
  | Some _ -> Ok near
  | None ->
      Walk_reads.map_check (reads w) ~around:(from, aim_wide_px)
        ~fallback:"the leg's end is not read"

(* A stuck ride backs toward the last point it reached, a short hold. *)
and back_off w ~from ~toward =
  let heading = Leg.bearing from toward in
  let px = Float.min aim_back_px (Walk_reads.distance from toward) in
  let hold_ms = int_of_float (px /. w.physics.speed *. ms_per_s) in
  let* () = Map_walk.face w.map ~heading_deg:heading in
  let held_ms = w.map.walk_forward ~hold_ms in
  Ok (Dead_reckoning.reckon w.physics from ~heading ~hold_ms:held_ms)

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
  (* An aim leg has no minimap to trust (a cave): after a battle the map is
     read along the whole leg, from the last pin to the leg's own. *)
  | Battle_over, p :: _ when is_aim w p ->
      let* near =
        Walk_reads.map_check_between (reads w) prev p.pin
          ~fallback:"reading wider around the reckoned end"
      in
      let* checked =
        match near with
        | Some _ -> Ok near
        | None ->
            Walk_reads.map_check (reads w) ~around:(at, aim_wide_px)
              ~fallback:"going on from the hold's reckoned end"
      in
      go w ~prev
        ~pos:(Some (Option.value checked ~default:at))
        ~resumes:(resumes + 1) points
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

(* An aim route's last point, a confirm, read farther than this from its pin:
   the walk ended short (a rock), not at its end. *)
let aim_end_slack_px = 15.

let check_aim_end w waypoints (pos, stopped, _) =
  match (List.rev waypoints, pos) with
  | (last : Leg.waypoint) :: _, Some (Some p)
    when (not stopped) && is_aim w last
         && List.mem last.name w.confirm
         && Walk_reads.distance p last.pin
            > Float.max aim_end_slack_px last.stop_radius ->
      Error
        (Engine_run.Failure.cause "aim_end_off"
           (Printf.sprintf "SV %s: the route ended at %s, %.0f px from %s."
              w.name
              (Walk_reads.point_text (Some p))
              (Walk_reads.distance p last.pin)
              last.name))
  | _ -> Ok ()

let walk_route ?start ?(start_unread = false) ?ride_speed ?(confirm = [])
    ?(aim = []) ?steady map rider ~name ~by waypoints =
  let* physics = Map_walk.checked_physics by in
  let physics =
    match ride_speed with
    | Some speed -> { physics with Stick_walk.Move_physics.speed }
    | None -> physics
  in
  let w = { map; rider; name; by; confirm; aim; physics; steady } in
  let* walked = walk w ~start ~unread:start_unread waypoints in
  let* () = check_aim_end w waypoints walked in
  Arrival_check.at_walk_end ~name waypoints walked
