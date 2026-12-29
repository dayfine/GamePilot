type t = { left : float; right : float; at_ms : float }

let wrap = Sv_rules.Goal_route.wrap

let of_box ~camera ~at_ms (box : Switch.Native_box.t) =
  let direction column =
    wrap (camera +. Sv_rules.Camera_focal.degrees_right (float_of_int column))
  in
  { left = direction box.x; right = direction (box.x + box.w); at_ms }

let middle t = Sv_ways.Way_shown.halfway t.left t.right
