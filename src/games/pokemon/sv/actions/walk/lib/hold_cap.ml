(* From an estimate (no read confirms where the player is) a hold goes at
   most [estimate_hold_ms], then reads: a wrong estimate costs a short ride,
   not a whole leg's. *)
let estimate_hold_ms = 3_000

let cap_ms ~confirm ~reckoned =
  if confirm then Confirm_arrival.hold_ms
  else if reckoned > 0 then estimate_hold_ms
  else max_int

let capped ~confirm ~reckoned hold_ms = hold_ms > cap_ms ~confirm ~reckoned

let hold_text ~planned_ms hold_ms =
  if hold_ms = planned_ms then Printf.sprintf "hold %d ms" hold_ms
  else Printf.sprintf "hold %d ms of %d (capped: then read)" hold_ms planned_ms
