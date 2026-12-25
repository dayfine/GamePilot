let finished finish =
  match Menu_input.attempt finish with
  | Ok (Some v) -> Ok v
  | Ok None -> Error "caught, but the dialogs after it did not end"
  | Error cause ->
      Error
        ("caught, but a step after it failed: "
        ^ Pokemon_engine.Failure.cause_to_string cause)
