module Log = Sv_place.Place_log

type kept = { asked : Log.map list; seen : Wire.Camera_place.t }

type t = {
  maps : Log.map list;
  probe : Log.map list -> Wire.probe_spec;
  log : string -> unit;
  mutable asked : Log.map list;
  mutable place : Log.t option;  (** [None] before the first walk *)
  mutable kept : kept list;  (** this batch's, the newest first *)
  mutable last_seq : int option;
  mutable in_battle : bool;
  mutable told_no_maps : bool;
}

let id = "place"
let origin : Sv_motion.Goal_walk.pose = { x = 0.; y = 0.; heading = 0. }

(* Boxes in 640 x 360 pixels: the game's picture less its frame, and what
   stands still on it: the player, the minimap, the line of text and the
   corner at the bottom left. Read as the maps were made. *)
type study_box = { left : float; top : float; right : float; bottom : float }

let study_w = 640.
let study_h = 360.
let read_box = { left = 8.; top = 22.; right = 632.; bottom = 352. }

let still =
  [
    { left = 262.; top = 135.; right = 378.; bottom = 352. };
    { left = 505.; top = 232.; right = 640.; bottom = 352. };
    { left = 60.; top = 262.; right = 505.; bottom = 352. };
    { left = 0.; top = 328.; right = 140.; bottom = 352. };
  ]

let exclude b : Wire.Keyframe_match.box =
  {
    x = b.left /. study_w;
    y = b.top /. study_h;
    w = (b.right -. b.left) /. study_w;
    h = (b.bottom -. b.top) /. study_h;
  }

(* Within the game's picture, wherever it sits in the frame. *)
let box ~(picture : Wire.box) : Wire.box =
  let b = exclude read_box in
  {
    x = picture.x +. (b.x *. picture.w);
    y = picture.y +. (b.y *. picture.h);
    w = b.w *. picture.w;
    h = b.h *. picture.h;
  }

(* Read as often as it can be, the place held the sticks up (p99 170 ms late
   for 73); at this pace it did not. *)
let min_dt_ms = 300.

let upload (m : Point_map_files.map) =
  ( m.place.name,
    Effects.Camera_place.upload_map ~points:m.points ~descriptors:m.descriptors
  )

let probe ~picture (params : Wire.Camera_place.params) hashes maps =
  let hash (m : Log.map) = List.assoc_opt m.name hashes in
  Wire.camera_place_probe ~id ~box:(box ~picture) ~delivery:Latest
    { params with maps = List.filter_map hash maps }

let make ~picture ~log (files : Point_map_files.t) =
  let hashes = List.map upload files.maps in
  let params =
    Wire.Camera_place.params ~exclude:(List.map exclude still) ~min_dt_ms
      ~focal:files.focal
  in
  let maps = List.map (fun (m : Point_map_files.map) -> m.place) files.maps in
  let asked = Log.nearest maps origin in
  let first =
    List.filter_map (fun (m : Log.map) -> List.assoc_opt m.name hashes) asked
  in
  Result.map
    (fun params ->
      {
        maps;
        probe = probe ~picture params hashes;
        log;
        asked;
        place = None;
        kept = [];
        last_seq = None;
        in_battle = false;
        told_no_maps = false;
      })
    (params first)

let holding ~picture ~log files f =
  match Option.map (make ~picture ~log) files with
  | None -> f None
  | Some (Error e) ->
      log ("place: not read, " ^ e);
      f None
  | Some (Ok t) ->
      Effects.with_probes [ t.probe t.asked ] (fun () -> f (Some t))

let place_at t ~t_ms =
  match t.place with Some place -> place | None -> Log.start ~t_ms origin

(* Between two batches only: during one, the session asks {!saw} inside its own
   handler, where no effect may be performed. *)
let choose_maps t =
  let t_ms = Effects.now () in
  let near = Log.nearest t.maps (Log.due (place_at t ~t_ms) ~t_ms) in
  if near <> t.asked then (
    Effects.Camera_place.swap [ t.probe near ];
    t.asked <- near)

let still_for hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 0.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let tilt = function
  | Some (s : Wire.stick) -> (s :> float * float)
  | None -> (0., 0.)

(* {!Sv_actions.Story_input.stick_move_presses} read back. *)
let moves_of : Wire.command -> Sv_rules.Walk_args.stick_move list = function
  | Wait { wait_ms } -> [ still_for wait_ms ]
  | Press { buttons; left_stick; right_stick; hold_ms; cooldown_ms } ->
      let x, y = tilt left_stick and right_stick = tilt right_stick in
      let jump = List.mem Wire.B buttons
      and dash = List.mem Wire.LStick buttons in
      [ { x; y; right_stick; hold_ms; jump; dash }; still_for cooldown_ms ]

let sent cs ~t_ms t =
  let moves = List.concat_map moves_of cs in
  t.place <- Some (Log.sent (place_at t ~t_ms) ~t_ms moves)

let saw m ~in_battle t =
  if in_battle then t.in_battle <- true;
  match Effects.probe m id with
  | Some (Wire.Camera_place seen) when t.last_seq <> Some seen.seq ->
      t.last_seq <- Some seen.seq;
      t.kept <- { asked = t.asked; seen } :: t.kept
  | _ -> ()

let log_no_maps t (seen : Wire.Camera_place.t) =
  if not t.told_no_maps then
    t.log (Printf.sprintf "place at %.0f ms: no maps here" seen.t_ms);
  t.told_no_maps <- true

let log_kept t place { asked; seen } =
  if Log.covered t.maps (Log.due place ~t_ms:seen.t_ms) then (
    let place, line = Log.read place ~maps:asked seen in
    t.told_no_maps <- false;
    t.log line;
    place)
  else (
    log_no_maps t seen;
    place)

let race_ended ~stopped_at t =
  let log_all place =
    let place = List.fold_left (log_kept t) place (List.rev t.kept) in
    let place =
      Option.fold ~none:place
        ~some:(fun t_ms -> Log.sent place ~t_ms [])
        stopped_at
    in
    if t.in_battle then Log.lost place else place
  in
  t.place <- Option.map log_all t.place;
  t.kept <- [];
  t.in_battle <- false
