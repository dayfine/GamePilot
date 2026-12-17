type game_steps = {
  stand_still : unit -> unit;
  read_sightings : unit -> Camera_aim.sighting list;
  turn : x:float -> hold_ms:int -> unit;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

(* The right stick turns the camera 0.083 to 0.092 degrees a ms at full tilt
   (Steer_ride's riding measure, the meadow simulator's walking fit): 500 ms
   is about 45 degrees, under the view's 68-degree width, so a landmark
   anywhere on its area's row shows in one of the steps. *)
let scan_turn_ms = 500
let most_scan_turns = 7

let in_view (landmark : Camera_aim.landmark) sightings =
  match Camera_aim.best landmark.matcher sightings with
  | Some s -> Camera_aim.is_landmark landmark.matcher s.score
  | None -> false

let lost steps (landmark : Camera_aim.landmark) =
  steps.failed "landmark_lost_after_flee"
    (Printf.sprintf
       "%s did not show in %d camera turns of about 45 degrees after a wild \
        battle was fled: the walk would go on from the heading the battle \
        left."
       landmark.template most_scan_turns)

let rec scan steps landmark ~turns =
  if in_view landmark (steps.read_sightings ()) then (
    steps.log
      (Printf.sprintf "re-aim: %s in view after %d camera turns."
         landmark.Camera_aim.template turns);
    true)
  else if turns >= most_scan_turns then false
  else (
    steps.turn ~x:1. ~hold_ms:scan_turn_ms;
    scan steps landmark ~turns:(turns + 1))

let align steps rate landmark =
  let aim : Camera_aim.game_steps =
    {
      read_sightings = steps.read_sightings;
      turn = steps.turn;
      log = steps.log;
    }
  in
  Camera_aim.align aim rate landmark
  |> Result.map_error (fun e ->
         steps.failed (Camera_aim.error_code e)
           (Camera_aim.error_detail landmark e))

let not_found steps (landmark : Camera_aim.landmark) =
  steps.failed "landmark_not_found"
    (Printf.sprintf "%s did not show in %d camera turns of about 45 degrees."
       landmark.template most_scan_turns)

let seek steps rate (landmark : Camera_aim.landmark) =
  steps.log ("seek: looking for " ^ landmark.template ^ ".");
  steps.stand_still ();
  if scan steps landmark ~turns:0 then align steps rate landmark
  else Error (not_found steps landmark)

let run steps rate (landmark : Camera_aim.landmark) =
  steps.log
    ("re-aim: a wild battle was fled; looking for " ^ landmark.template ^ ".");
  steps.stand_still ();
  if not (scan steps landmark ~turns:0) then Error (lost steps landmark)
  else
    match align steps rate landmark with
    | Ok () -> Ok ()
    | Error _ ->
        steps.log
          ("re-aim: retrying " ^ landmark.template ^ " after obstruction.");
        steps.stand_still ();
        if scan steps landmark ~turns:0 then align steps rate landmark
        else Error (lost steps landmark)
