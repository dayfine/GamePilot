let ms_per_s = 1000.

(* Every hold is a fresh dash (Story_input.dash_forward clicks the left stick
   after its lead): the game drops the dash when the stick is let go, so one
   after a battle, a turn or a stop clicks again. *)
let dash_long_moves ~from_px ~ride ~dash ~log ~hold_ms =
  let px = Dead_reckoning.hold_px Map_walk.ride_physics ~hold_ms in
  if px >= from_px then (
    let speed = Map_walk.dash_physics.speed in
    let dash_ms = Float.to_int (Float.round (px /. speed *. ms_per_s)) in
    log (Printf.sprintf "dashing %.0f px: %d ms." px dash_ms);
    dash ~hold_ms:dash_ms)
  else ride ~hold_ms

let forward from_px ~ride ~dash ~log =
  match from_px with
  | None -> ride
  | Some from_px -> dash_long_moves ~from_px ~ride ~dash ~log
