module Live = Sv_actions.Live_box_party_moves

let failed kind result =
  Result.map_error (Engine_run.Failure.cause ~repeats:false kind) result

let deposit ~log ~(backend : Wire.backend) zone =
  failed "box_deposit" (Live.deposit ~log ~picture:backend.viewport zone)

let withdraw ~log ~(backend : Wire.backend) zone =
  failed "box_withdraw" (Live.withdraw ~log ~picture:backend.viewport zone)
