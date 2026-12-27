type limits = {
  least : float;
  most : float;
  fills : float;  (** grass that ends here or higher reaches the top *)
  horizon : float;  (** the end of open ground is at most so far below it *)
}

(* The picture's top is 23.2 degrees above its middle. *)
let limits = { least = 6.; most = 8.; fills = -23.; horizon = 7. }

let step ~edge_below ~tilted =
  let by = edge_below -. tilted in
  if Float.abs by < limits.least then 0.
  else Float.max (-.limits.most) (Float.min limits.most by)

type ground = Level | May_slope

let step_if_horizon ground ~edge_below ~tilt ~tilted =
  let by = step ~edge_below ~tilted in
  let as_the_horizon = tilt +. edge_below <= limits.horizon in
  if edge_below <= limits.fills && (as_the_horizon || ground = Level) then
    let looks_down = tilt +. tilted in
    if looks_down < limits.least then 0. else Float.max by (-.looks_down)
  else if as_the_horizon then by
  else 0.
