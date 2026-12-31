module Legs = Sv_rules.Route_legs

type t =
  | Round of { came : float; side : Legs.side }
  | Toward of { heading : float; within_deg : float }

let wrap = Sv_rules.Goal_route.wrap

(* From here on the picture shows only what is on the side turned to. *)
let turned_deg = 45.

(* What was seen less than this far off needs no turn. *)
let near_enough_deg = 10.
let round_to side ~came = Round { came; side }

let toward heading ~came =
  let off = Float.abs (wrap (heading -. came)) in
  Toward { heading; within_deg = Float.max near_enough_deg (off -. turned_deg) }

let to_the (side : Legs.side) deg =
  match side with Right -> deg | Left -> -.deg

(* A camera turned to the other side has all of the turn before it. One on its
   way to what was seen may be far behind how the player was told to run. *)
let is_under_way (look : Way_shown.t) = function
  | Round { came; side } ->
      to_the side (wrap (look.camera -. came)) < turned_deg
  | Toward { heading; within_deg } ->
      Float.abs (wrap (look.camera -. heading)) > within_deg
