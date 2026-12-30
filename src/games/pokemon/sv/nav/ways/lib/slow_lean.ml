type t = { deg : float; seen_ms : float option }

let none = { deg = 0.; seen_ms = None }
let wrap = Sv_rules.Goal_route.wrap

(* All of it runs the player into the rocks that stand out of a wall. *)
let part = 0.75

(* One reading may be 30 degrees off the next. *)
let eased_ms = 4_000.

(* Time without pictures, as in a battle, counts for no more than this. *)
let longest_gap_ms = 500.

let look t ~at_ms ~lead ~wanted =
  let since_ms =
    Float.max 0. (at_ms -. Option.value t.seen_ms ~default:at_ms)
  in
  let nearer = 1. -. exp (-.Float.min longest_gap_ms since_ms /. eased_ms) in
  let whole = part *. wrap (wanted -. lead) in
  { deg = t.deg +. (nearer *. (whole -. t.deg)); seen_ms = Some at_ms }

let heading t ~lead = wrap (lead +. t.deg)
