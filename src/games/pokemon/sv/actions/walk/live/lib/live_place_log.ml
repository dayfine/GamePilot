module Maps = Sv_place.Place_maps
module Belief = Sv_place.Place_belief
module Estimate = Sv_place.Walk_estimate

type kept = {
  asked : Maps.map list;
  seen : Wire.Camera_place.t;
  read_ms : float;  (** when it was known *)
}

type t = {
  maps : Maps.map list;
  probe : Maps.map list -> Wire.probe_spec;
  log : string -> unit;
  mutable asked : Maps.map list;
  mutable walk : Estimate.t ref option;  (** whose sticks go out *)
  mutable belief : Belief.t;  (** the log's own, by those sticks *)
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

let upload (m : Point_map_files.map) =
  ( m.place.name,
    Effects.Camera_place.upload_map ~points:m.points ~descriptors:m.descriptors
  )

let probe ~picture (params : Wire.Camera_place.params) hashes maps =
  let hash (m : Maps.map) = List.assoc_opt m.name hashes in
  Wire.camera_place_probe ~id ~box:(box ~picture) ~delivery:Latest
    { params with maps = List.filter_map hash maps }

let make ~(delays : Sv_motion.Loop_delays.t) ~picture ~log
    (files : Point_map_files.t) =
  let hashes = List.map upload files.maps in
  let params =
    Wire.Camera_place.params ~exclude:(List.map exclude still)
      ~min_dt_ms:delays.map_read_every_ms ~focal:files.focal
  in
  let maps = List.map (fun (m : Point_map_files.map) -> m.place) files.maps in
  let asked = Maps.nearest maps origin in
  let first =
    List.filter_map (fun (m : Maps.map) -> List.assoc_opt m.name hashes) asked
  in
  Result.map
    (fun params ->
      {
        maps;
        probe = probe ~picture params hashes;
        log;
        asked;
        walk = None;
        belief = Belief.start ~t_ms:0. origin;
        kept = [];
        last_seq = None;
        in_battle = false;
        told_no_maps = false;
      })
    (params first)

let sticks t : Belief.sticks =
  let sent =
    Option.fold t.walk ~none:Sv_motion.Sent_sticks.none ~some:(fun estimate ->
        Estimate.sticks !estimate)
  in
  { motion = Sv_motion.Motion.on_foot; sent }

let at t ~t_ms = Belief.at (sticks t) t.belief ~t_ms

let choose_maps t =
  let near = Maps.nearest t.maps (at t ~t_ms:(Effects.now ())) in
  if near <> t.asked then (
    Effects.Camera_place.swap [ t.probe near ];
    t.asked <- near)

(* Another walk counts its own sticks: the log goes on from where the last one's
   have the player. *)
let begins t (walk : Sv_dodging.Frame_listener.walk) =
  let same = Option.fold t.walk ~none:false ~some:(( == ) walk.estimate) in
  if not same then (
    let t_ms = Effects.now () in
    t.belief <- Belief.start ~t_ms (at t ~t_ms);
    t.walk <- Some walk.estimate);
  choose_maps t

let saw t (m : Effects.measurements) =
  if Option.is_some (Sv_readers.Battle_menu.read m) then t.in_battle <- true;
  match Effects.probe m id with
  | Some (Wire.Camera_place seen) when t.last_seq <> Some seen.seq ->
      t.last_seq <- Some seen.seq;
      t.kept <- { asked = t.asked; seen; read_ms = m.t_ms } :: t.kept
  | _ -> ()

let log_no_maps t (seen : Wire.Camera_place.t) =
  if not t.told_no_maps then
    t.log (Printf.sprintf "place at %.0f ms: no maps here" seen.t_ms);
  t.told_no_maps <- true

(* What becomes of the place a picture shows; the log goes on from there. *)
let judge t { asked; seen; read_ms } : Sv_place.Place_log.told =
  match Maps.place ~maps:asked seen with
  | Error why -> Unread why
  | Ok place ->
      let taken_ms = seen.t_ms and sticks = sticks t in
      let due = Belief.due sticks t.belief ~t_ms:taken_ms in
      let belief, believed =
        Belief.look sticks t.belief { taken_ms; read_ms; place }
      in
      t.belief <- belief;
      if Option.is_some believed then Believed { place; due }
      else Unexpected { place; due }

let log_kept t ({ asked; seen; _ } as kept) =
  if Maps.covered t.maps (at t ~t_ms:seen.t_ms) then (
    t.told_no_maps <- false;
    t.log (Sv_place.Place_log.line ~maps:asked seen (judge t kept)))
  else log_no_maps t seen

let after_battle t =
  let t_ms = Effects.now () in
  let landing = Sv_place.Flee_landing.counted (at t ~t_ms) in
  t.belief <- Belief.start ~error:landing.off.error ~t_ms landing.place

let ended t () =
  List.iter (log_kept t) (List.rev t.kept);
  if t.in_battle then after_battle t;
  t.kept <- [];
  t.in_battle <- false

let listener t : Sv_dodging.Frame_listener.t =
  { probes = []; begins = begins t; saw = saw t; ended = ended t }

let holding ~delays ~picture ~log files f =
  match Option.map (make ~delays ~picture ~log) files with
  | None -> f []
  | Some (Error e) ->
      log ("place: not read, " ^ e);
      f []
  | Some (Ok t) ->
      Effects.with_probes [ t.probe t.asked ] (fun () -> f [ listener t ])
