open Pokemon_engine
module A = Frlg_actions

let kept_for_a_person ~log ~mode held (failure : Failure.t) =
  let why =
    match failure.reason with
    | Handler { code; _ } when code = needs_takeover_code -> None
    | _ -> A.Unsaved_shiny.reason held
  in
  match why with
  | None -> failure
  | Some why ->
      log ("[Run] failed: " ^ Failure.reason_to_string failure.reason);
      A.Rng_reset.hand_over ~log mode why;
      let cause = Failure.cause ~repeats:true needs_takeover_code why in
      { failure with reason = Handler cause }

let guard ~log ~mode held outcome =
  Result.map_error (kept_for_a_person ~log ~mode held) outcome
