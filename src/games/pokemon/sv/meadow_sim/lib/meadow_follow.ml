module World = Meadow_world
module Walk = Sv_rules.Walk_args

type far = { aim : Camera_aim.landmark; bearing : float }

(* A template as wide as the area-zero tree templates at scale 1.0. *)
let width_px = 120
let centre_x = 960
let target_x = centre_x - (width_px / 2)
let full_turn = 360.
let half_turn = 180.

(* The ncc a far tree scores when the template sits on it, and the bar the
   plans set. *)
let seen_score = 0.8
let min_score = 0.6

let at bearing =
  {
    bearing;
    aim =
      {
        template = Printf.sprintf "sim-far-%.0f.png" bearing;
        area = { x = 0; y = 0; w = 1920; h = 600 };
        target_x;
        tolerance_px = 40;
        matcher = Grey_ncc { min_score; scales = [ 1.0 ] };
      };
  }

let wrap d =
  let d = Float.rem d full_turn in
  if d > half_turn then d -. full_turn
  else if d < -.half_turn then d +. full_turn
  else d

let quarter_turn = 90.

(* The landmark's left edge across the frame, by the camera's own focal
   length. *)
let left_px (w : World.t) ~off =
  let x = float_of_int centre_x +. (w.cam.focal *. tan (World.radians off)) in
  int_of_float x - (width_px / 2)

(* None behind the camera or past the frame's edge. *)
let sightings (w : World.t) far =
  let off = wrap (far.bearing -. w.camera) in
  let left = left_px w ~off in
  if
    Float.abs off >= quarter_turn
    || left < 0
    || left + width_px > far.aim.area.w
  then []
  else
    [ { Camera_aim.scale = 1.; left_px = left; width_px; score = seen_score } ]

let random_heading rng = Random.State.float rng full_turn

(* The camera's settle after a hold, as the game's taps wait. *)
let settle_ms = 300.

let reaim_steps ~idle ~failed ~log (w : World.t) far :
    Sv_walk.Flee_reaim.game_steps =
  {
    stand_still = (fun () -> idle ~right:(0., 0.) settle_ms);
    read_sightings = (fun () -> sightings w far);
    turn =
      (fun ~x ~hold_ms ->
        idle ~right:(x, 0.) (float_of_int hold_ms);
        idle ~right:(0., 0.) settle_ms);
    failed;
    log;
  }

let turns (m : Walk.stick_move) = fst m.right_stick <> 0.

let turned ~dead_ms ~turn_deg_per_ms deg (m : Walk.stick_move) =
  if turns m then
    deg
    +. fst m.right_stick
       *. Float.max 0. (float_of_int m.hold_ms -. dead_ms)
       *. turn_deg_per_ms
  else deg

(* Pieces newest first, each its moves newest first. *)
let stretches ~dead_ms ~turn_deg_per_ms moves =
  let step (pieces, deg) (m : Walk.stick_move) =
    let deg' = turned ~dead_ms ~turn_deg_per_ms deg m in
    match pieces with
    | (ms, _) :: rest
      when not (turns m && List.exists (fun x -> not (turns x)) ms) ->
        ((m :: ms, deg') :: rest, deg')
    | _ -> (([ m ], deg') :: pieces, deg')
  in
  let pieces, _ = List.fold_left step ([], 0.) moves in
  List.rev_map (fun (ms, deg) -> (List.rev ms, at deg)) pieces
