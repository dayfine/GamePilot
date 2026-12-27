module Frame = Sv_motion.Plane_frame
module Time_duration = Units.Time_duration

type t = { at : (float * float) option; speed : float * float }

let none = (0., 0.)
let unknown = { at = None; speed = none }
let speed t = t.speed

(* A track's speed comes from about as long. *)
let evened_over_s = 0.5

(* A step this long between two looks is taken for a place corrected. *)
let leap = 1.

let moved t ~at:((x, y) as at) ~dt =
  let dt = Time_duration.in_seconds dt in
  let speed =
    match t.at with
    | Some _ when dt <= 0. -> t.speed
    | Some (x0, y0) when Float.hypot (x -. x0) (y -. y0) < leap ->
        let share = 1. -. exp (-.dt /. evened_over_s) in
        let toward was step = was +. (share *. ((step /. dt) -. was)) in
        let along, across = t.speed in
        (toward along (x -. x0), toward across (y -. y0))
    | Some _ | None -> none
  in
  { at = Some at; speed }

let carried ~(from : Frame.t) ~(onto : Frame.t) t =
  {
    at = Option.map (Frame.carried ~from ~onto) t.at;
    speed = Frame.along_axes (from.heading -. onto.heading) t.speed;
  }

(* A standing Pokémon read [share] nearer than it is seems to run along with the
   player at that share of the player's pace. Far ones, on ground lower than the
   player's, are read at about half their distance or less. *)
let most_share = 0.9

(* The player slower than this carries nothing along. *)
let least_pace = 0.1

let beyond (along, across) (va, vc) =
  let pace2 = (along *. along) +. (across *. across) in
  let share =
    if pace2 < least_pace *. least_pace then 0.
    else
      ((va *. along) +. (vc *. across)) /. pace2
      |> Float.min most_share |> Float.max 0.
  in
  Float.hypot (va -. (share *. along)) (vc -. (share *. across))
