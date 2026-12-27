(* The game ignores a smaller part (the dead zone of [Motion.on_foot], rounded
   up), so one is left out or raised to this. *)
let least_part = 0.11
let half_turn = 180.

let part v =
  if Float.abs v >= least_part then v
  else if Float.abs v < least_part /. 2. then 0.
  else Float.copy_sign least_part v

let toward degrees =
  let angle = degrees *. Float.pi /. half_turn in
  (part (sin angle), part (cos angle))
