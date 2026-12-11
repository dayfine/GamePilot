module Leg = Stick_walk.Map_leg

let point_text = Walk_reads.point_text

let off_target ~name (w : Leg.waypoint) pos =
  Engine_run.Failure.cause "leg_off_target"
    (Printf.sprintf "SV %s: wanted %s %s, at %s." name w.name
       (point_text (Some w.pin)) (point_text pos))

let pin_lost ~name (w : Leg.waypoint) =
  Engine_run.Failure.cause "map_pin_not_read"
    (Printf.sprintf "SV %s: minimap position not read on the way to %s." name
       w.name)

let interrupted ~name (w : Leg.waypoint) ~resumes =
  Engine_run.Failure.cause "leg_interrupted"
    (Printf.sprintf
       "SV %s: %s interrupted %d times; something stops the walk there." name
       w.name resumes)
