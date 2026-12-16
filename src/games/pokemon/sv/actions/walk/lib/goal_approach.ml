module G = Sv_rules.Keyframe_gate

type game_steps = {
  read_hits : unit -> G.hit list option;
  read_gate : unit -> G.hit list option;
  turn : deg:float -> unit;
  walk_in : hold_ms:int -> (unit, Engine_run.Failure.cause) result;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let step_deg = 45.
let steps_round = 8
let least_turn_deg = Sv_rules.Keyframe_steer.deadband_deg

(* A reading reaches the walk about 0.8 s after its frame (run 99.56-1), and a
   running walk stopped on it stood 1.6 s past the spot in the meadow sim. So
   the walk in goes in short steps, each checked standing on a reading from
   after it: the walk stops within a step of where the gate first holds. *)
let pulse_ms = 400

let wanted_yaw (r : G.reference) =
  match r.yaw_deg with Some w -> (w.low +. w.high) /. 2. | None -> 0.

(* A picture holds on its inliers and scale; its yaw is what is turned. *)
let holds (r : G.reference) (h : G.hit) =
  G.reference_holds { r with yaw_deg = None } h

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

let rec walk_in steps (a : Sv_rules.Goal_route.approach) ~left_ms =
  if gate_holds steps a then (
    steps.log
      (Printf.sprintf "goal approach: the gate holds standing, %d ms unwalked."
         left_ms);
    Ok ())
  else if left_ms <= 0 then Error (not_reached steps a)
  else
    let hold_ms = min pulse_ms left_ms in
    Result.bind (steps.walk_in ~hold_ms) (fun () ->
        walk_in steps a ~left_ms:(left_ms - hold_ms))

let found steps a i turn =
  steps.log
    (Printf.sprintf
       "goal approach: the spot's pictures hold %.0f deg round; turning %.1f \
        deg and walking in."
       (float_of_int i *. step_deg)
       turn);
  if Float.abs turn >= least_turn_deg then steps.turn ~deg:turn;
  walk_in steps a ~left_ms:a.Sv_rules.Goal_route.walk_in_ms

let not_found steps =
  steps.failed "approach_not_found"
    "none of the spot's pictures held once round."

let rec look steps (a : Sv_rules.Goal_route.approach) i =
  match read steps a with
  | Some turn -> found steps a i turn
  | None when i + 1 >= steps_round -> Error (not_found steps)
  | None ->
      steps.turn ~deg:step_deg;
      look steps a (i + 1)

let run steps a = look steps a 0
