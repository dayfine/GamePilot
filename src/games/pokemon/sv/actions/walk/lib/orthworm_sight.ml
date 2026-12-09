type game_steps = {
  read_orthworm : unit -> bool;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let limit_ms = 3000.
let frames_in_a_row = 2

let not_seen steps =
  steps.failed "walk_no_end"
    (Printf.sprintf "Orthworm not in sight within %.0f ms of the walk." limit_ms)

let until_in_sight steps =
  let deadline = steps.now () +. limit_ms in
  let rec look run =
    if run >= frames_in_a_row then Ok (steps.log "Orthworm in sight.")
    else if steps.now () > deadline then Error (not_seen steps)
    else look (if steps.read_orthworm () then run + 1 else 0)
  in
  look 0
