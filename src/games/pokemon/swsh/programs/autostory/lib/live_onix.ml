module Walk = Swsh_actions.Screen_walk
open Swsh_readers

let submit_one cmd = ignore (Effects.submit [ cmd ])

let read_onix_x () =
  Option.bind (Switch.Fresh_frame.read ()) Onix_finder.center_x

let turn_camera_by ~x ~hold_ms =
  Result.map submit_one (Camera_turn.press ~x ~y:0. ~hold_ms)

let walk_ahead ms =
  match Switch.Stick_tilt.tilt ~degrees:0. ~duration_ms:ms ~release_ms:0 () with
  | Error detail -> Error (Engine_run.Failure.cause "walk_ahead" detail)
  | Ok cmd -> (
      match
        Live_walk_screen.race_with_grace ~grace_ms:0. cmd
          ~stop:(fun _ -> false)
          ~until_screen:true
      with
      | Walk.Stopped _ -> Ok true
      | Walk.Finished -> Ok false)

let battle_started () =
  match Switch.Fresh_frame.read () with
  | None -> false
  | Some m -> (
      match Live_walk_screen.classify_walk m with
      | Walk.Battle | Walk.Endpoint Fade_white -> true
      | _ -> false)

let run_walk_at_onix ~picture ~log _ _ =
  let steps : Walk_at_onix.game_steps =
    {
      find = read_onix_x;
      turn_camera = turn_camera_by;
      walk_ahead;
      battle_started;
      log;
    }
  in
  Effects.with_probes (Onix_finder.probes ~picture) (fun () ->
      Walk_at_onix.run steps)

let choose_move mash_steps _ args =
  match Move_choice.up_of_args args with
  | Error msg -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" msg)
  | Ok up -> Move_choice.run mash_steps ~up
