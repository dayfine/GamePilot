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
let degrees_per_turn = 360.
let ms_per_s = 1000

let stick_of_bearing deg =
  let r = deg *. 2. *. Float.pi /. degrees_per_turn in
  (Float.sin r, Float.cos r)

let door_failed steps message = Error (steps.failed "door_failed" message)

(* The last bearing read and when. *)
type seen = { bearing : float; at : float }

let read_log steps (icon : Sv_readers.Minimap_gym_icon.icon) =
  steps.log
    (Printf.sprintf "Gym icon at %.0f deg, %.0f px." icon.bearing_deg
       icon.distance_px);
  { bearing = icon.bearing_deg; at = steps.now () }

(* The bearing to push on: this read's, else the last one within its grace. *)
let bearing steps ~last =
  match (steps.read_icon (), last) with
  | Some icon, _ -> Ok (read_log steps icon)
  | None, Some seen when steps.now () -. seen.at < float_of_int lost_grace_ms ->
      Ok seen
  | None, Some _ ->
      door_failed steps
        (Printf.sprintf "the Gym icon read nothing for %.1f s, no door."
           (float_of_int lost_grace_ms /. float_of_int ms_per_s))
  | None, None -> door_failed steps "no Gym icon on the minimap."

let rec go steps ~deadline ~last =
  if steps.now () >= deadline then
    door_failed steps
      (Printf.sprintf "no door within %d s of walking toward the Gym icon."
         (limit_ms / ms_per_s))
  else
    Result.bind (bearing steps ~last) (fun seen ->
        if steps.push ~stick:(stick_of_bearing seen.bearing) ~hold_ms:push_ms
        then Ok ()
        else go steps ~deadline ~last:(Some seen))

let until_door steps =
  go steps ~deadline:(steps.now () +. float_of_int limit_ms) ~last:None
