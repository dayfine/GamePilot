module Failure = Engine_run.Failure
module Landmark = Swsh_readers.Camera_landmark

let ( let* ) = Result.bind

(* The camera keeps swinging a moment after the stick is let go. *)
let camera_settle_ms = 300

let turn ~x ~hold_ms =
  match Wire.stick x 0. with
  | Error _ -> ()
  | Ok right_stick ->
      ignore
        (Effects.submit
           [ Wire.press ~right_stick ~hold_ms ~cooldown_ms:camera_settle_ms [] ])

let find name =
  Option.to_result
    ~none:(Failure.cause "unknown_landmark" name)
    (Landmark.find name)

let probe ~picture (landmark : Landmark.t) =
  let* bytes =
    Repo_io.Repo_files.read_bytes landmark.asset
    |> Result.map_error (Failure.cause "missing_landmark_asset")
  in
  let hash = Effects.upload_template bytes in
  Option.to_result
    ~none:(Failure.cause "landmark_off_picture" landmark.id)
    (Landmark.probe ~picture landmark ~hash)

let align ~picture ~log name =
  let* landmark = find name in
  let* probe = probe ~picture landmark in
  let read_left_px () =
    Option.bind (Switch.Fresh_frame.read ()) (Landmark.left_px landmark)
  in
  Effects.with_probes [ probe ] (fun () ->
      Swsh_actions.Camera_align.align
        { read_left_px; turn; log }
        ~target_x:landmark.target_x ~tolerance_px:landmark.tolerance_px)
