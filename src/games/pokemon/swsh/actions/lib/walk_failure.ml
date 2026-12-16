module Failure = Engine_run.Failure

let battle = Failure.cause "battle_on_screen" "battle interrupted the walk"

let unknown =
  Failure.cause "walk_unknown_screen" "unrecognised screen during walk"

let early_end =
  Failure.cause "walk_early_end" "screen event before the last leg"

let wrong_endpoint endpoint =
  Failure.cause "walk_wrong_end"
    ("unexpected walk endpoint: " ^ Engine_rules.Stick_endpoint.name endpoint)

let timed_out endpoint duration_ms =
  Failure.cause "walk_no_end"
    (Printf.sprintf "%s did not show within %d ms of the last leg"
       (Engine_rules.Stick_endpoint.name endpoint)
       duration_ms)

let no_wall = Failure.cause "walk_no_wall" "legs ran out before reaching a wall"
let no_legs = Failure.cause ~repeats:true "walk_no_legs" "walk needs a leg"
