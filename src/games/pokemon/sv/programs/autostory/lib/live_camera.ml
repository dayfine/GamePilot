module Failure = Engine_run.Failure
module Aim = Switch.Landmark_aim

let assets = "src/games/pokemon/sv/assets/landmarks/"

let failure landmark e =
  Failure.cause (Aim.error_code e) (Aim.error_detail landmark e)

let read_template (landmark : Camera_aim.landmark) =
  Repo_io.Repo_files.read_bytes (assets ^ landmark.template)
  |> Result.map_error (Failure.cause "missing_landmark_asset")

let absent ~picture ~log landmark =
  Result.bind (read_template landmark) (fun template_png ->
      match
        Aim.align ~picture ~log ~template_png Sv_rules.camera_tap_rate landmark
      with
      | Error (Aim.Aim (Camera_aim.Not_seen _)) -> Ok ()
      | Ok () | Error (Aim.Aim (Camera_aim.Not_aimed _)) ->
          Error
            (Failure.cause "landmark_seen"
               (landmark.template
              ^ " is on screen: the player is where the plan says it has left."
               ))
      | Error e -> Error (failure landmark e))

let align ~picture ~log landmark =
  Result.bind (read_template landmark) (fun template_png ->
      Aim.align ~picture ~log ~template_png Sv_rules.camera_tap_rate landmark
      |> Result.map_error (failure landmark))
