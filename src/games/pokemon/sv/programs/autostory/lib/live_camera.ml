module Failure = Engine_run.Failure
module Aim = Switch.Landmark_aim

let assets = "src/games/pokemon/sv/assets/landmarks/"

let failure landmark e =
  Failure.cause (Aim.error_code e) (Aim.error_detail landmark e)

let read_template (landmark : Camera_aim.landmark) =
  Repo_io.Repo_files.read_bytes (assets ^ landmark.template)
  |> Result.map_error (Failure.cause "missing_landmark_asset")

let align ~picture ~log landmark =
  Result.bind (read_template landmark) (fun template_png ->
      Aim.align ~picture ~log ~template_png Sv_rules.camera_tap_rate landmark
      |> Result.map_error (failure landmark))
