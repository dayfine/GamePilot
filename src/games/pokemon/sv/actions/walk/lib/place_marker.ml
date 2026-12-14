module Input = Sv_actions.Story_input

type cursor_push = { stick : float * float; hold_ms : int; settle_ms : int }

let ( let* ) = Result.bind
let frame_width = 1920.
let frame_height = 1080.

(* The templates' blobs: pokecenter_icon.png 36 x 36, fast_travel_icon.png 23
   x 21. *)
let pokecenter_half_px = 18.
let fast_travel_half_width = 11.5
let fast_travel_half_height = 10.5

let icon_half_size : Sv_rules.Fly_route.flypoint -> float * float = function
  | Pokecenter -> (pokecenter_half_px, pokecenter_half_px)
  | Fast_travel -> (fast_travel_half_width, fast_travel_half_height)

let icon_corner flypoint (icon : Sv_readers.Map_pokecenter_icons.icon) =
  let hw, hh = icon_half_size flypoint in
  ((icon.x -. hw) /. frame_width, (icon.y -. hh) /. frame_height)

(* The vector from [at] to [corner], frame px. *)
let offset_px ~at:(ax, ay) (cx, cy) =
  ((cx -. ax) *. frame_width, (cy -. ay) *. frame_height)

let distance2 ~at corner =
  let dx, dy = offset_px ~at corner in
  (dx *. dx) +. (dy *. dy)

let nearest ~at corners =
  List.fold_left
    (fun best c ->
      match best with
      | Some b when distance2 ~at b <= distance2 ~at c -> best
      | _ -> Some c)
    None corners

type push_shape = {
  half_tilt : float;
  far_scale : float;
  near_scale : float;
  near_dist2 : float;
  near_tilt : float;
  very_near_dist2 : float;
  very_near_tilt : float;
  on_spot_px : float;
  tick_ms : int;
  min_ticks : int;
  release_ms : int;
  bounce_dist2 : float;
  bounce_after : int;
  bounce_wait_ms : int;
}

(* The fork's constants (move_cursor_to_position_offset_from_flypoint). *)
let fork =
  {
    half_tilt = 0.5;
    far_scale = 0.29;
    near_scale = 0.1;
    near_dist2 = 1000.;
    near_tilt = 0.25;
    very_near_dist2 = 5.;
    very_near_tilt = 0.5;
    on_spot_px = 1.01;
    tick_ms = 8;
    min_ticks = 3;
    release_ms = 240;
    bounce_dist2 = 100.;
    bounce_after = 4;
    bounce_wait_ms = 500;
  }

let clamp v = Float.max (-1.) (Float.min 1. v)

let tilt_and_scale dist2 =
  if dist2 < fork.very_near_dist2 then
    (fork.near_tilt *. fork.very_near_tilt, fork.near_scale)
  else if dist2 < fork.near_dist2 then (fork.near_tilt, fork.near_scale)
  else (1., fork.far_scale)

let bounce_ms ~dist2 ~attempt =
  if dist2 > fork.bounce_dist2 && attempt > fork.bounce_after then
    fork.bounce_wait_ms
  else 0

(* Half tilt toward the icon over its distance, a quarter of that and a shorter
   hold within 31.6 px, half again within 2.2 px, held 8 ms per tick
   ([distance * 0.29] or [* 0.1] ticks, 3 at least), 500 ms more when over 10
   px after attempt 4. *)
let push_toward ~at ~attempt corner =
  let dist2 = distance2 ~at corner in
  if Float.sqrt dist2 < fork.on_spot_px then None
  else
    let dx, dy = offset_px ~at corner in
    let magnitude = Float.max (Float.sqrt dist2) 1. in
    let tilt, scale = tilt_and_scale dist2 in
    let along d = d *. fork.half_tilt /. magnitude *. tilt in
    let ticks = Float.to_int (Float.round (magnitude *. scale)) in
    Some
      {
        stick = (clamp (along dx), -.clamp (along dy));
        hold_ms = max ticks fork.min_ticks * fork.tick_ms;
        settle_ms = fork.release_ms + bounce_ms ~dist2 ~attempt;
      }

let cursor_attempts = 20
let retry_limit_ms = 120_000

let read_corners (steps : Overworld_menu.game_steps) flypoint =
  let icons =
    match (flypoint : Sv_rules.Fly_route.flypoint) with
    | Pokecenter -> steps.read_pokecenter_icons ()
    | Fast_travel -> steps.read_fast_travel_icons ()
  in
  List.map (icon_corner flypoint) icons

let no_icon_text flypoint =
  Printf.sprintf "no %s icon on the map."
    (Sv_rules.Fly_route.flypoint_name flypoint)

let push (steps : Overworld_menu.game_steps) { stick; hold_ms; settle_ms } =
  Input.stick_with steps.submit stick ~hold_ms ~release_ms:settle_ms

(* The fork's loop: read, push toward the nearest, until on the spot or the
   attempts are spent. *)
let move_cursor (steps : Overworld_menu.game_steps) flypoint ~at =
  let next attempt =
    Option.map (push_toward ~at ~attempt)
      (nearest ~at (read_corners steps flypoint))
  in
  let rec go attempt =
    if attempt >= cursor_attempts then Ok ()
    else
      match next attempt with
      | None -> Error (steps.failed "marker_failed" (no_icon_text flypoint))
      | Some None -> Ok (steps.log "SV place_marker: the icon is on the spot.")
      | Some (Some p) ->
          push steps p;
          go (attempt + 1)
  in
  go 0

let nudge_release_ms = 1000
let back_gap_ms = 2000

let zoom (steps : Overworld_menu.game_steps) : Sv_rules.Action.map_zoom -> unit
    = function
  | Keep_zoom -> ()
  | Zoom_in -> Input.press steps.submit Wire.ZR
  | Zoom_out -> Input.press steps.submit Wire.ZL

let nudge (steps : Overworld_menu.game_steps) stick ~hold_ms =
  if hold_ms > 0 then
    Input.stick_with steps.submit stick ~hold_ms ~release_ms:nudge_release_ms
  else Input.wait steps.submit nudge_release_ms

let place_once steps (spot : Sv_rules.Action.marker_spot) =
  let* () = Overworld_menu.open_map steps in
  zoom steps spot.zoom;
  nudge steps spot.nudge_stick ~hold_ms:spot.nudge_ms;
  let* () = move_cursor steps spot.flypoint ~at:spot.at in
  Input.press steps.submit Wire.A;
  Input.press steps.submit Wire.A;
  Overworld_menu.back_to_overworld steps ~gap_ms:back_gap_ms

let failed_text = "no marker placed within 2 minutes."

let run (steps : Overworld_menu.game_steps) spot =
  let deadline = steps.now () +. float_of_int retry_limit_ms in
  let rec go () =
    match place_once steps spot with
    | Ok () -> Ok (steps.log "SV place_marker: the marker is placed.")
    | Error _ when steps.now () >= deadline ->
        Error (steps.failed "marker_failed" failed_text)
    | Error cause ->
        steps.log
          ("SV place_marker: "
          ^ Engine_run.Failure.cause_to_string cause
          ^ "; again.");
        let* () = Overworld_menu.back_to_overworld steps ~gap_ms:back_gap_ms in
        go ()
  in
  go ()
