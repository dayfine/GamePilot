type turn = { at_ms : int; heading_deg : float }

type t = {
  face_deg : float;
  pre_ms : int;
  open_ms : int;
  total_ms : int;
  turns : turn list;
}

let default_pre_ms = 100
let jump_ms = 140
let open_press_ms = 100
let min_release_ms = 100
let full_turn_deg = 360.
let half_turn_deg = 180.
let is_heading d = Float.is_finite d && d >= 0. && d < full_turn_deg

let turn_error ~last ~total_ms { at_ms; heading_deg } =
  if not (is_heading heading_deg) then
    Some "each turn's heading must be a compass heading in [0, 360)."
  else if at_ms <= last || at_ms >= total_ms then
    Some "turns must come in time order, after pre_ms and before total_ms."
  else None

let check_turns ~pre_ms ~total_ms turns =
  let rec go last = function
    | [] -> Ok ()
    | tn :: rest -> (
        match turn_error ~last ~total_ms tn with
        | Some e -> Error e
        | None -> go tn.at_ms rest)
  in
  go pre_ms turns

let make ?(turns = []) ~face_deg ~pre_ms ~open_ms ~total_ms () =
  let jump_end_ms = pre_ms + jump_ms in
  if not (is_heading face_deg) then
    Error "face must be a compass heading in [0, 360)."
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
  else
    Result.map
      (fun () -> { face_deg; pre_ms; open_ms; total_ms; turns })
      (check_turns ~pre_ms ~total_ms turns)

(* A glide flies where the stick points from the camera (heading = camera +
   stick angle), and the camera stays put in the air: a camera tap and a stick
   tilt turn it alike. Turns are the compass headings flown, played with the
   stick alone. This is the heading the stick points at [t]: the last turn at
   or before it, else the facing. *)
let heading_at { face_deg; turns; _ } t =
  List.fold_left
    (fun h { at_ms; heading_deg } -> if at_ms <= t then heading_deg else h)
    face_deg turns

(* The stick toward [heading] seen from a camera at [face], at full tilt, as
   [Switch.Stick_tilt.toward] tilts it: straight on is (0, 1). *)
let steer ~face heading =
  let rel = Float.rem (heading -. face +. full_turn_deg) full_turn_deg in
  let rel = if rel > half_turn_deg then rel -. full_turn_deg else rel in
  let r = rel *. Float.pi /. half_turn_deg in
  (Float.sin r, Float.cos r)

let move ~jump (x, y) hold_ms : Walk_args.stick_move =
  { x; y; right_stick = (0., 0.); hold_ms; jump; dash = false }

let moves ?camera_deg ({ face_deg; pre_ms; open_ms; total_ms; turns } as g) =
  let camera = Option.value camera_deg ~default:face_deg in
  let jump_end = pre_ms + jump_ms and open_end = open_ms + open_press_ms in
  let cuts =
    List.sort_uniq Int.compare
      ([ 0; pre_ms; jump_end; open_ms; open_end; total_ms ]
      @ List.map (fun tn -> tn.at_ms) turns)
  in
  let pressed t =
    (t >= pre_ms && t < jump_end) || (t >= open_ms && t < open_end)
  in
  let rec go = function
    | a :: (b :: _ as rest) ->
        let stick =
          if a < pre_ms then (0., 0.) else steer ~face:camera (heading_at g a)
        in
        move ~jump:(pressed a) stick (b - a) :: go rest
    | [ _ ] | [] -> []
  in
  go cuts

let ride = { Walk_args.default with by = Ride }
let mount = { ride with path = Legs [] }

let fly ~camera_deg g =
  { ride with path = Timed_sticks (moves ~camera_deg g); wild = Abort }

let walks g =
  ( { ride with path = Legs [ { angle_deg = g.face_deg; walk_ms = 0 } ] },
    fly ~camera_deg:g.face_deg g )

let turn_to_string { at_ms; heading_deg } =
  Printf.sprintf "%.0f at %dms" heading_deg at_ms

let to_string { face_deg; pre_ms; open_ms; total_ms; turns } =
  let turns =
    match turns with
    | [] -> ""
    | _ -> ", turns " ^ String.concat ", " (List.map turn_to_string turns)
  in
  Printf.sprintf "glide face %.0f (pre %dms, open %dms, total %dms%s)" face_deg
    pre_ms open_ms total_ms turns
