type t = { angle_deg : float; walk_ms : int }

let to_string { angle_deg; walk_ms } =
  Printf.sprintf "[%g, %d]" angle_deg walk_ms
