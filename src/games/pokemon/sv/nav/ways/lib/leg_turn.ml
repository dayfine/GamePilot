module Legs = Sv_rules.Route_legs

type t =
  | Round of { came : float; side : Legs.side }
  | Toward of { within_deg : float }

let wrap = Sv_rules.Goal_route.wrap

let to_the (side : Legs.side) deg =
  match side with Right -> deg | Left -> -.deg

(* From here on the picture shows only what is on the side turned to. *)
let turned_deg = 45.

(* What was seen less than this far off needs no turn. *)
let near_enough_deg = 10.
let round_to side ~came = Round { came; side }

let toward heading ~came =
  let off = Float.abs (wrap (heading -. came)) in
  Toward { within_deg = Float.max near_enough_deg (off -. turned_deg) }

(* A camera turned to the other side has all of the turn before it. What was
   seen may be read elsewhere since: the turn ends there. *)
let is_under_way t ~leads_at (look : Way_shown.t) =
  match t with
  | Round { came; side } ->
      to_the side (wrap (look.camera -. came)) < turned_deg
  | Toward { within_deg } ->
      Float.abs (wrap (look.camera -. leads_at)) > within_deg
