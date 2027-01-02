module Frame = Sv_motion.Plane_frame

type t = { enabled : bool; origin : (float * float) option }

(* While the player is within this distance of the walk's start, sightings in
   front belong to the companions standing outside the door. *)
let start_run = 1.5
let span = 3.5
let make ~enabled = { enabled; origin = None }

let carried t ~from ~onto =
  { t with origin = Option.map (Frame.carried ~from ~onto) t.origin }

let in_zone (p : Overworld_camera.pokemon) =
  p.ahead >= 0. && p.ahead <= span && Float.abs p.side <= span

let partition_from ~origin ~at sightings =
  let moved = Float.hypot (fst at -. fst origin) (snd at -. snd origin) in
  if moved <= start_run then
    let companions, pokemon = List.partition in_zone sightings in
    ({ enabled = true; origin = Some origin }, companions, pokemon)
  else ({ enabled = false; origin = Some origin }, [], sightings)

let partition t ~at sightings =
  if not t.enabled then (t, [], sightings)
  else partition_from ~origin:(Option.value t.origin ~default:at) ~at sightings
