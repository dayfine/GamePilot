type game_steps = {
  read_icon : unit -> Sv_readers.Minimap_gym_icon.icon option;
  push : stick:float * float -> hold_ms:int -> bool;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let push_ms = 400
let lost_grace_ms = 1500
let limit_ms = 20_000
let stall_pushes = 3
let stall_px = 1.
let side_step_ms = 500
let side_steps = 4
let side_ms = List.init side_steps (fun i -> (i + 1) * side_step_ms)
let degrees_per_turn = 360.
let quarter_turn = 90.
let ms_per_s = 1000

let stick_of_bearing deg =
  let r = deg *. 2. *. Float.pi /. degrees_per_turn in
  (Float.sin r, Float.cos r)

let door_failed steps message = Error (steps.failed "door_failed" message)

(* The last bearing and distance read and when. *)
type seen = { bearing : float; distance : float; at : float }

(* Fresh reads since the distance last fell by [stall_px], and how many
   side-steps so far. *)
type progress = { closest : float; still : int; sides : int }

let read_log steps (icon : Sv_readers.Minimap_gym_icon.icon) =
  steps.log
    (Printf.sprintf "Gym icon at %.0f deg, %.0f px." icon.bearing_deg
       icon.distance_px);
  { bearing = icon.bearing_deg; distance = icon.distance_px; at = steps.now () }

(* The bearing to push on: this read's (fresh), else the last one within its
   grace. *)
let bearing steps ~last =
  match (steps.read_icon (), last) with
  | Some icon, _ -> Ok (read_log steps icon, true)
  | None, Some seen when steps.now () -. seen.at < float_of_int lost_grace_ms ->
      Ok (seen, false)
  | None, Some _ ->
      door_failed steps
        (Printf.sprintf "the Gym icon read nothing for %.1f s, no door."
           (float_of_int lost_grace_ms /. float_of_int ms_per_s))
  | None, None -> door_failed steps "no Gym icon on the minimap."

let progressed p (seen : seen) ~fresh =
  if not fresh then p
  else if seen.distance < p.closest -. stall_px then
    { p with closest = seen.distance; still = 0 }
  else { p with still = p.still + 1 }

(* A walk stopped on something (a flagpole, a bench) steps aside, right of
   the bearing then left, each time longer. *)
let side_step steps (seen : seen) p =
  let n = p.sides mod List.length side_ms in
  let side = if n mod 2 = 0 then quarter_turn else -.quarter_turn in
  let ms = List.nth side_ms n in
  steps.log (Printf.sprintf "no closer: %.0f ms to the side." (float_of_int ms));
  let entered =
    steps.push ~stick:(stick_of_bearing (seen.bearing +. side)) ~hold_ms:ms
  in
  (entered, { p with still = 0; sides = p.sides + 1 })

let push_once steps seen p =
  if p.still >= stall_pushes then side_step steps seen p
  else (steps.push ~stick:(stick_of_bearing seen.bearing) ~hold_ms:push_ms, p)

let rec go steps ~deadline ~last p =
  if steps.now () >= deadline then
    door_failed steps
      (Printf.sprintf "no door within %d s of walking toward the Gym icon."
         (limit_ms / ms_per_s))
  else
    Result.bind (bearing steps ~last) (fun (seen, fresh) ->
        let entered, p = push_once steps seen (progressed p seen ~fresh) in
        if entered then Ok () else go steps ~deadline ~last:(Some seen) p)

let until_door steps =
  go steps
    ~deadline:(steps.now () +. float_of_int limit_ms)
    ~last:None
    { closest = Float.infinity; still = 0; sides = 0 }
