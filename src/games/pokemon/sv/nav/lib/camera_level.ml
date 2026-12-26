type limits = {
  least : float;
  most : float;
  fills : float;  (** grass that ends here or higher reaches the top *)
  horizon : float;  (** the end of open ground is at most so far below it *)
}

(* The picture's top is 23.2 degrees above its middle. On recorded walks the end
   of flat ground lay up to 3 degrees below the horizon, that of a slope 15 to
   30, or 10 seen from a camera that was raised. *)
let limits = { least = 6.; most = 8.; fills = -23.; horizon = 7. }

let step ~edge_below ~tilted =
  let by = edge_below -. tilted in
  if Float.abs by < limits.least then 0.
  else Float.max (-.limits.most) (Float.min limits.most by)

let step_if_open ~lost ~edge_below ~tilt ~tilted =
  let by = step ~edge_below ~tilted in
  let as_the_horizon = tilt +. edge_below <= limits.horizon in
  if edge_below <= limits.fills && (as_the_horizon || lost) then
    if tilt +. tilted < limits.least then 0.
    else Float.max by (-.(tilt +. tilted))
  else if as_the_horizon then by
  else 0.
