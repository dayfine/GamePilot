module S = Sv_rules.Keyframe_steer

type game_steps = {
  stand_still : unit -> unit;
  read_hits : unit -> Sv_rules.Keyframe_gate.hit list option;
  turn : x:float -> hold_ms:int -> unit;
  log : string -> unit;
}

let most_fixes = 3

type tries = { scans : int; fixes : int }

let image (steer : S.t) i =
  match List.nth_opt steer.waypoints i with Some w -> w.image | None -> "?"

let lost steps steer i =
  steps.log
    (Printf.sprintf
       "keyframe re-aim: %s not seen once round; going on as the camera faces."
       (image steer i));
  Ok ()

let rec look steps ~rate_deg_per_ms ~turned steer i ~at_ms tries =
  steps.stand_still ();
  let reading =
    Option.bind (steps.read_hits ()) (S.read_waypoint steer i ~turned ~at_ms)
  in
  match reading with
  | Some c -> fix steps ~rate_deg_per_ms ~turned steer i ~at_ms tries c
  | None when tries.scans >= Flee_reaim.most_scan_turns -> lost steps steer i
  | None ->
      steps.turn ~x:1. ~hold_ms:Flee_reaim.scan_turn_ms;
      look steps ~rate_deg_per_ms ~turned steer i ~at_ms
        { tries with scans = tries.scans + 1 }

(* A waypoint in view: on heading, or turned toward it and read again. *)
and fix steps ~rate_deg_per_ms ~turned steer i ~at_ms tries c =
  match S.turn_deg steer c with
  | None ->
      steps.log ("keyframe re-aim: on heading, " ^ S.off_text steer c ^ ".");
      Ok ()
  | Some _ when tries.fixes >= most_fixes ->
      steps.log
        ("keyframe re-aim: still off after the turns, " ^ S.off_text steer c
       ^ "; going on.");
      Ok ()
  | Some deg ->
      steps.log ("keyframe re-aim: " ^ S.off_text steer c ^ ".");
      steps.turn
        ~x:(if deg > 0. then 1. else -1.)
        ~hold_ms:(S.tap_ms ~rate_deg_per_ms deg);
      look steps ~rate_deg_per_ms ~turned steer i ~at_ms
        { tries with fixes = tries.fixes + 1 }

let run steps ~rate_deg_per_ms steer ~turned ~at_ms =
  let i = S.nearest steer ~at_ms in
  look steps ~rate_deg_per_ms ~turned steer i ~at_ms { scans = 0; fixes = 0 }
