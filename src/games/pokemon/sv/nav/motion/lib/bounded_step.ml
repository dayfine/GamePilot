type t = { least : float; most : float }

let toward { least; most } error =
  if Float.abs error < least then 0.
  else Float.max (-.most) (Float.min most error)
