module S = Sv_rules.Keyframe_steer

type game_steps = {
  stand_still : unit -> unit;
  read_hits : unit -> Sv_rules.Keyframe_gate.hit list option;
  turn : x:float -> hold_ms:int -> unit;
  log : string -> unit;
}

let most_fixes = 3

(* Centered outward sweep steps [(x, hold_ms)] from the starting heading:
   narrow checks +45 then -45 deg (then returns +45 to 0 if unseen);
   full checks +45, -45, +90, -90, +135, -135, +180 deg. *)
let narrow_sweep =
  [ (1., Flee_reaim.scan_turn_ms); (-1., 2 * Flee_reaim.scan_turn_ms) ]

let narrow_return = (1., Flee_reaim.scan_turn_ms)

let full_sweep =
  let s = Flee_reaim.scan_turn_ms in
  [
    (1., s);
    (-1., 2 * s);
    (1., 3 * s);
    (-1., 4 * s);
    (1., 5 * s);
    (-1., 6 * s);
    (1., 7 * s);
  ]

let full_return = (-1., 4 * Flee_reaim.scan_turn_ms)

type plan = {
  sweep : (float * int) list;
  restore : (float * int) option;
  narrow : bool;
  fixes : int;
}

let image (steer : S.t) i =
  match List.nth_opt steer.waypoints i with Some w -> w.image | None -> "?"

let lost steps steer i =
  steps.log
    (Printf.sprintf
       "keyframe re-aim: %s not seen once round; going on as the camera faces."
       (image steer i));
  Ok ()

let kept_heading steps steer i =
  steps.log
    (Printf.sprintf
       "keyframe re-aim: %s not in view; keeping pre-battle heading."
       (image steer i));
  Ok ()

let rec look steps ~rate_deg_per_ms ~turned steer i ~at_ms plan =
  steps.stand_still ();
  match
    Option.bind (steps.read_hits ()) (S.read_waypoint steer i ~turned ~at_ms)
  with
  | Some c -> fix steps ~rate_deg_per_ms ~turned steer i ~at_ms plan c
  | None -> unseen steps ~rate_deg_per_ms ~turned steer i ~at_ms plan

and unseen steps ~rate_deg_per_ms ~turned steer i ~at_ms plan =
  match (plan.sweep, plan.restore) with
  | (x, hold_ms) :: rest, _ ->
      steps.turn ~x ~hold_ms;
      look steps ~rate_deg_per_ms ~turned steer i ~at_ms
        { plan with sweep = rest }
  | [], Some (x, hold_ms) ->
      steps.turn ~x ~hold_ms;
      if plan.narrow then kept_heading steps steer i else lost steps steer i
  | [], None -> lost steps steer i

(* A waypoint in view: on heading, or turned toward it and read again. *)
and fix steps ~rate_deg_per_ms ~turned steer i ~at_ms plan c =
  match S.turn_deg steer c with
  | None ->
      steps.log ("keyframe re-aim: on heading, " ^ S.off_text steer c ^ ".");
      Ok ()
  | Some _ when plan.fixes >= most_fixes ->
      steps.log
        ("keyframe re-aim: still off after the turns, " ^ S.off_text steer c
       ^ "; going on.");
      Ok ()
  | Some deg ->
      steps.log ("keyframe re-aim: " ^ S.off_text steer c ^ ".");
      steps.turn
        ~x:(if deg > 0. then 1. else -1.)
        ~hold_ms:(S.tap_ms ~rate_deg_per_ms deg);
      let next =
        { plan with sweep = []; restore = None; fixes = plan.fixes + 1 }
      in
      look steps ~rate_deg_per_ms ~turned steer i ~at_ms next

let run steps ?(scan = true) ~rate_deg_per_ms steer ~turned ~at_ms =
  let i = S.nearest steer ~at_ms in
  let plan =
    if scan then
      {
        sweep = full_sweep;
        restore = Some full_return;
        narrow = false;
        fixes = 0;
      }
    else
      {
        sweep = narrow_sweep;
        restore = Some narrow_return;
        narrow = true;
        fixes = 0;
      }
  in
  look steps ~rate_deg_per_ms ~turned steer i ~at_ms plan
