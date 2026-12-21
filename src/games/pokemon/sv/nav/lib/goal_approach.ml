module G = Sv_rules.Keyframe_gate

type step = Stepped | Fled

type game_steps = {
  read_hits : unit -> G.hit list option;
  read_gate : unit -> G.hit list option;
  turn : deg:float -> unit;
  walk_in : hold_ms:int -> (step, Engine_run.Failure.cause) result;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

(* Targeted scan: check straight ahead, sweep the front-left 90 deg first
   (-30, -60, -90), then front-right (+30, +60, +90) for a 180 deg front cone;
   only sweep the back 180 deg (+120..+240) if nothing holds ahead (e.g. spun
   around after a wild battle). *)
let step_deg = 30.
let front_left_steps = 3
let right_steps = 8

let scan_angles =
  0.
  :: (List.init front_left_steps (fun i -> -.float_of_int (i + 1) *. step_deg)
     @ List.init right_steps (fun i -> float_of_int (i + 1) *. step_deg))

let least_turn_deg = Sv_rules.Keyframe_steer.deadband_deg
let max_look_yaw_deg = 32.
let max_relooks = 2
let recenter_pulses = 3

(* A reading reaches the walk about 0.8 s after its frame (run 99.56-1), and a
   running walk stopped on it stood 1.6 s past the spot in the overworld sim. So
   the walk in goes in short steps, each checked standing on a reading from
   after it: the walk stops within a step of where the gate first holds. *)
let pulse_ms = 400

let wanted_yaw (r : G.reference) =
  match r.yaw_deg with Some w -> (w.low +. w.high) /. 2. | None -> 0.

(* A picture holds on its inliers, scale, and being within the camera's view;
   its yaw is what is turned. *)
let holds (r : G.reference) (h : G.hit) =
  G.reference_holds { r with yaw_deg = None } h
  && Float.abs (G.yaw_deg h) <= max_look_yaw_deg

let pick refs hits =
  let best =
    List.fold_left2
      (fun best r h ->
        match best with
        | Some (_, (b : G.hit)) when b.inliers >= h.G.inliers -> best
        | _ when holds r h -> Some (r, h)
        | _ -> best)
      None refs hits
  in
  Option.map (fun (r, h) -> wanted_yaw r -. G.yaw_deg h) best

let read steps (a : Sv_rules.Goal_route.approach) =
  match steps.read_hits () with
  | Some hits when List.length hits = List.length a.look -> pick a.look hits
  | _ -> None

let gate_holds steps (a : Sv_rules.Goal_route.approach) =
  match steps.read_gate () with
  | Some hits when List.length hits = List.length a.gate.references ->
      G.holds a.gate hits
  | _ -> false

let not_reached steps (a : Sv_rules.Goal_route.approach) =
  steps.failed "keyframe_not_reached"
    (Printf.sprintf
       "walked in %d ms in steps and the key frames never held (%s)."
       a.walk_in_ms (G.to_string a.gate))

let rec walk_in steps (a : Sv_rules.Goal_route.approach) ~relooks ~pulses
    ~left_ms =
  if gate_holds steps a then (
    steps.log
      (Printf.sprintf "goal approach: the gate holds standing, %d ms unwalked."
         left_ms);
    Ok ())
  else if left_ms <= 0 then Error (not_reached steps a)
  else (
    if pulses > 0 && pulses mod recenter_pulses = 0 then
      Option.iter
        (fun turn ->
          if Float.abs turn >= least_turn_deg then steps.turn ~deg:turn)
        (read steps a);
    step_in steps a ~relooks ~pulses ~left_ms)

and step_in steps a ~relooks ~pulses ~left_ms =
  let hold_ms = min pulse_ms left_ms in
  let next_left = left_ms - hold_ms in
  let next_pulses = pulses + 1 in
  match steps.walk_in ~hold_ms with
  | Error _ as err -> err
  | Ok Stepped ->
      walk_in steps a ~relooks ~pulses:next_pulses ~left_ms:next_left
  | Ok Fled when relooks > 0 ->
      steps.log
        "goal approach: wild battle during walk-in; looking for the spot again.";
      look steps a ~relooks:(relooks - 1) ~left_ms ~at:0. scan_angles
  | Ok Fled -> walk_in steps a ~relooks ~pulses:next_pulses ~left_ms:next_left

and found steps a ~relooks ~left_ms at turn =
  steps.log
    (Printf.sprintf
       "goal approach: the spot's pictures hold %.0f deg from start; turning \
        %.1f deg and walking in."
       at turn);
  if Float.abs turn >= least_turn_deg then steps.turn ~deg:turn;
  walk_in steps a ~relooks ~pulses:0 ~left_ms

and not_found steps =
  steps.failed "approach_not_found"
    "none of the spot's pictures held once round."

and look steps (a : Sv_rules.Goal_route.approach) ~relooks ~left_ms ~at =
  function
  | [] -> Error (not_found steps)
  | angle :: rest -> (
      let delta = angle -. at in
      if Float.abs delta >= least_turn_deg then steps.turn ~deg:delta;
      match read steps a with
      | Some turn -> found steps a ~relooks ~left_ms angle turn
      | None -> look steps a ~relooks ~left_ms ~at:angle rest)

let run steps (a : Sv_rules.Goal_route.approach) =
  if gate_holds steps a then (
    steps.log "goal approach: the gate already holds standing.";
    Ok ())
  else
    look steps a ~relooks:max_relooks ~left_ms:a.walk_in_ms ~at:0. scan_angles
