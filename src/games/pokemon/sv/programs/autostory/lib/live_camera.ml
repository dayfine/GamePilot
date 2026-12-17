module Failure = Engine_run.Failure
module Aim = Switch.Landmark_aim

let assets = "src/games/pokemon/sv/assets/landmarks/"

let failure landmark e =
  Failure.cause (Aim.error_code e) (Aim.error_detail landmark e)

let read_template (landmark : Camera_aim.landmark) =
  Repo_io.Repo_files.read_bytes (assets ^ landmark.template)
  |> Result.map_error (Failure.cause "missing_landmark_asset")

let align_template ~picture ~log landmark =
  Result.bind (read_template landmark) (fun template_png ->
      Aim.align ~picture ~log ~template_png Sv_rules.camera_tap_rate landmark
      |> Result.map_error (failure landmark))

(* A landmark read by colour: the plan decoder admits only readers
   [Sv_walk.Reader_landmark] knows. *)
let align_read ~picture ~log (landmark : Camera_aim.landmark) =
  match Sv_walk.Reader_landmark.watch ~picture landmark with
  | None ->
      Error
        (Failure.cause "unknown_landmark_reader"
           (landmark.template ^ " is not a landmark reader SV knows"))
  | Some w ->
      Aim.align_watch ~log Sv_rules.camera_tap_rate landmark w
      |> Result.map_error (failure landmark)

let align ~picture ~log (landmark : Camera_aim.landmark) =
  match landmark.matcher with
  | Colour_reader -> align_read ~picture ~log landmark
  | Colour_mse _ | Grey_ncc _ -> align_template ~picture ~log landmark
