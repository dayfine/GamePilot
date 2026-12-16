let ms_per_s = 1000.

(* The ride's ms for [dashed_ms] of a dash: the same distance at the ride's
   speed, so dead reckoning ({!Map_walk}'s ride physics) counts a cut dash as
   far as it went. A whole dash counts its whole hold. *)
let ride_ms ~hold_ms ~dash_ms ~dashed_ms =
  if dashed_ms >= dash_ms then hold_ms
  else
    let px = Dead_reckoning.hold_px Map_walk.dash_physics ~hold_ms:dashed_ms in
    let speed = Map_walk.ride_physics.speed in
    min hold_ms (Float.to_int (Float.round (px /. speed *. ms_per_s)))

(* Every hold is a fresh dash (Story_input.dash_forward clicks the left stick
   after its lead while holding at [stick_deg]): the game drops the dash when
   the stick is let go, so one after a battle, a turn or a stop clicks again. *)
let dash_long_moves ~from_px ~ride ~dash ~log ~stick_deg ~hold_ms =
  let px = Dead_reckoning.hold_px Map_walk.ride_physics ~hold_ms in
  if px >= from_px then (
    let speed = Map_walk.dash_physics.speed in
    let dash_ms = Float.to_int (Float.round (px /. speed *. ms_per_s)) in
    log (Printf.sprintf "dashing %.0f px: %d ms." px dash_ms);
    let dashed_ms = dash ~stick_deg ~hold_ms:dash_ms in
    ride_ms ~hold_ms ~dash_ms ~dashed_ms)
  else ride ~stick_deg ~hold_ms

let forward from_px ~by ~hold ~log =
  match from_px with
  | None -> hold ~by
  | Some from_px ->
      dash_long_moves ~from_px ~ride:(hold ~by)
        ~dash:(hold ~by:Sv_rules.Walk_args.Ride_dash)
        ~log
