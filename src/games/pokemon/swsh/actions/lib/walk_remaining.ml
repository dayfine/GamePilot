let min_resume_ms = 250

let rec drop n xs =
  if n <= 0 then xs else match xs with [] -> [] | _ :: tl -> drop (n - 1) tl

let legs ~has_endpoint legs ~completed ~elapsed_ms =
  match drop completed legs with
  | [] -> []
  | leg :: rest ->
      let rem_ms = leg.Engine_rules.Stick_leg.walk_ms - elapsed_ms in
      if rest = [] && has_endpoint then
        [ { leg with walk_ms = max min_resume_ms rem_ms } ]
      else if rem_ms >= min_resume_ms then { leg with walk_ms = rem_ms } :: rest
      else rest

let walk (walk : Swsh_rules.walk) ~completed ~elapsed_ms =
  let has_endpoint = Option.is_some walk.endpoint in
  let legs = legs ~has_endpoint walk.legs ~completed ~elapsed_ms in
  let camera_x =
    drop (List.length walk.legs - List.length legs) walk.camera_x
  in
  let earliest_end_ms = max 0 (walk.earliest_end_ms - elapsed_ms) in
  { walk with legs; camera_x; wait_before_ms = 0; earliest_end_ms }
