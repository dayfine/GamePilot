module Live = Sv_actions.Live_box_party_moves

let failed kind result =
  Result.map_error (Engine_run.Failure.cause ~repeats:false kind) result

let run ~log ~(backend : Wire.backend) (action : Sv_rules.Action.t) =
  let picture = backend.viewport in
  match action with
  | Box_deposit zone -> failed "box_deposit" (Live.deposit ~log ~picture zone)
  | Box_withdraw zone ->
      failed "box_withdraw" (Live.withdraw ~log ~picture zone)
  | other ->
      failed "dispatch"
        (Error (Sv_rules.Action.to_string other ^ " is not a box move."))
