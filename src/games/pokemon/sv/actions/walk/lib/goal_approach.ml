module G = Sv_rules.Keyframe_gate

type game_steps = {
  read_hits : unit -> G.hit list option;
  turn : deg:float -> unit;
  walk_in : unit -> (unit, Engine_run.Failure.cause) result;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let step_deg = 45.
let steps_round = 8
let least_turn_deg = Sv_rules.Keyframe_steer.deadband_deg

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

let found steps i turn =
  steps.log
    (Printf.sprintf
       "goal approach: the spot's pictures hold %.0f deg round; turning %.1f \
        deg and walking in."
       (float_of_int i *. step_deg)
       turn);
  if Float.abs turn >= least_turn_deg then steps.turn ~deg:turn;
  steps.walk_in ()

let not_found steps =
  steps.failed "approach_not_found"
    "none of the spot's pictures held once round."

let rec look steps (a : Sv_rules.Goal_route.approach) i =
  match read steps a with
  | Some turn -> found steps i turn
  | None when i + 1 >= steps_round -> Error (not_found steps)
  | None ->
      steps.turn ~deg:step_deg;
      look steps a (i + 1)

let run steps a = look steps a 0
