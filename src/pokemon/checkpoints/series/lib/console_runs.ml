open Pokemon_engine

type outcome =
  | Passed
  | Failed_event
  | Failed_end_check
  | Stopped
  | Needs_takeover

type step = Return_to_save | Save_in_game | Keep_start_frame

let before_run ~already_at_start =
  if already_at_start then [] else [ Return_to_save ]

let after_run ~save_after_pass = function
  | Passed when save_after_pass -> [ Save_in_game; Keep_start_frame ]
  | Passed -> []
  | Failed_event | Failed_end_check -> [ Return_to_save ]
  | Stopped | Needs_takeover -> []

let after_emulator_run ~save_after_pass ~partial = function
  | Passed when save_after_pass && not partial -> [ Save_in_game ]
  | Passed | Failed_event | Failed_end_check | Stopped | Needs_takeover -> []

let outcome_of_failure : Failure.reason -> outcome = function
  | Not_at_end _ | Unmet_postconditions _ -> Failed_end_check
  | Handler { code; _ } when code = needs_takeover_code -> Needs_takeover
  | Handler _ | No_handler _ | Not_at_declared _ | Not_at_start _ ->
      Failed_event

let step_name = function
  | Return_to_save -> "return to the last save"
  | Save_in_game -> "save in the game"
  | Keep_start_frame -> "keep the start frame"

let outcome_name = function
  | Passed -> "passed"
  | Failed_event -> "an event failed"
  | Failed_end_check -> "an end check failed"
  | Stopped -> "stopped"
  | Needs_takeover -> "left for a person to take over"
