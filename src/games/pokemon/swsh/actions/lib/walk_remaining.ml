let min_resume_ms = 250
let sidestep_duration_ms = 600
let sidestep_angle_deg = 60.0
let full_circle_deg = 360.0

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
  let earliest_end_ms = max 0 (walk.earliest_end_ms - elapsed_ms) in
  { walk with legs; wait_before_ms = 0; earliest_end_ms }

(* A free camera's flow often reads too faint to count progress (a Rotom Bike
   in rain), so [remaining] would ride most of a broken leg again: resume by
   the time its stick was held instead. A fixed camera's flow progress already
   leaves out a battle intro's spin, so it keeps [remaining]. The area check is
   [remaining]'s, which drops it once the banner showed. *)
let after_battle (ran : Swsh_rules.walk) ~(remaining : Swsh_rules.walk)
    ~stopped_leg ~ridden_ms =
  match ran.style with
  | Steer -> remaining
  | Free_camera ->
      let rest = walk ran ~completed:stopped_leg ~elapsed_ms:ridden_ms in
      { rest with area = remaining.area }

let normalize_deg deg =
  let wrapped = Float.rem deg full_circle_deg in
  if wrapped < 0.0 then wrapped +. full_circle_deg else wrapped

let sidestep_heading ~attempt ~slide_heading_deg current_deg =
  match (attempt, slide_heading_deg) with
  | 0, Some slide_deg -> normalize_deg slide_deg
  | 0, None -> normalize_deg (current_deg +. sidestep_angle_deg)
  | _ -> normalize_deg (current_deg -. sidestep_angle_deg)

let prepend_sidestep ~attempt ~slide_heading_deg (walk : Swsh_rules.walk) =
  match walk.legs with
  | [] -> None
  | head :: _ ->
      let angle_deg =
        sidestep_heading ~attempt ~slide_heading_deg head.angle_deg
      in
      let dodge : Engine_rules.Stick_leg.t =
        { angle_deg; walk_ms = sidestep_duration_ms }
      in
      Some (angle_deg, { walk with legs = dodge :: walk.legs })
