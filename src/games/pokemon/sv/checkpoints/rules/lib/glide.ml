type t = { face_deg : float; pre_ms : int; open_ms : int; total_ms : int }

let default_pre_ms = 100
let jump_ms = 140
let open_press_ms = 100
let min_release_ms = 100
let full_turn_deg = 360.

let make ~face_deg ~pre_ms ~open_ms ~total_ms =
  let jump_end_ms = pre_ms + jump_ms in
  if not (Float.is_finite face_deg && face_deg >= 0. && face_deg < full_turn_deg)
  then Error "face must be a compass heading in [0, 360)."
  else if pre_ms < 0 then Error "pre_ms must be non-negative."
  else if open_ms < jump_end_ms + min_release_ms then
    Error
      (Printf.sprintf
         "open_ms must be at least %d (pre_ms, the %d ms jump, then %d ms with \
          B up)."
         (jump_end_ms + min_release_ms)
         jump_ms min_release_ms)
  else if total_ms <= open_ms + open_press_ms then
    Error
      (Printf.sprintf "total_ms must be more than open_ms + %d." open_press_ms)
  else Ok { face_deg; pre_ms; open_ms; total_ms }

let move ?(jump = false) y hold_ms : Walk_args.stick_move =
  { x = 0.; y; right_stick = (0., 0.); hold_ms; jump; dash = false }

let forward = 1.

let moves { pre_ms; open_ms; total_ms; _ } =
  [
    move 0. pre_ms;
    move ~jump:true forward jump_ms;
    move forward (open_ms - pre_ms - jump_ms);
    move ~jump:true forward open_press_ms;
    move forward (total_ms - open_ms - open_press_ms);
  ]

let walks g =
  let ride = { Walk_args.default with by = Ride } in
  ( { ride with path = Legs [ { angle_deg = g.face_deg; walk_ms = 0 } ] },
    { ride with path = Timed_sticks (moves g); wild = Abort } )

let to_string { face_deg; pre_ms; open_ms; total_ms } =
  Printf.sprintf "glide face %.0f (pre %dms, open %dms, total %dms)" face_deg
    pre_ms open_ms total_ms
