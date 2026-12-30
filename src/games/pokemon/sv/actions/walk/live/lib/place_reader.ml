module Maps = Sv_place.Place_maps
module Belief = Sv_place.Place_belief
module Estimate = Sv_place.Walk_estimate

type count = {
  at : t_ms:float -> Sv_motion.Goal_walk.pose;
  course : t_ms:float -> float option;
}

type reading = {
  maps : Maps.map list;
  seen : Wire.Camera_place.t;
  read_ms : float;
  place : (Sv_motion.Goal_walk.pose, Sv_place.Place_check.unread) result;
  covered : bool;
}

type looked = No_picture | No_place | Far_place | A_place

type t = {
  maps : Maps.map list;
  probe : Maps.map list -> Wire.probe_spec;
  mutable asked : Maps.map list;
  mutable count : count;  (** the maps asked are those near it *)
  mutable misses : int;  (** choices of maps in a row that read no place *)
  mutable looked : looked;  (** what the pictures since the last choice gave *)
  mutable newest : reading option;
  mutable shown : Belief.picture option;  (** the newest that has a place *)
  mutable led : Sv_dodging.Frame_listener.walk option;
  mutable at_menu : bool;  (** the last frame of a batch had a battle's menu *)
  log : string -> unit;
}

let id = "place"
let origin = Sv_motion.Walk_pose.origin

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
        asked;
        count = { at = (fun ~t_ms:_ -> origin); course = (fun ~t_ms:_ -> None) };
        misses = 0;
        looked = No_picture;
        newest = None;
        shown = None;
        led = None;
        at_menu = false;
        log;
      })
    (params first)

let holding ~delays ~picture ~log files f =
  match Option.map (make ~delays ~picture ~log) files with
  | None -> f None
  | Some (Error e) ->
      log ("place: not read, " ^ e);
      f None
  | Some (Ok t) ->
      Effects.with_probes [ t.probe t.asked ] (fun () -> f (Some t))

let hold_maps t maps =
  if maps <> t.asked then (
    Effects.Camera_place.swap [ t.probe maps ];
    t.asked <- maps)

let choose_maps t (count : count) =
  let t_ms = Effects.now () in
  (match t.looked with
  | No_picture | Far_place -> ()
  | No_place -> t.misses <- t.misses + 1
  | A_place -> t.misses <- 0);
  t.looked <- No_picture;
  t.count <- count;
  let due = count.at ~t_ms in
  let course = Option.value (count.course ~t_ms) ~default:due.heading in
  hold_maps t (Maps.after_misses t.maps due ~course ~misses:t.misses)

(* A place far from the count is a sign that these maps are the right ones, and
   the ones nearest the count are not: they stay until it is believed. *)
let looked t { place; seen; _ } =
  match (place, t.looked) with
  | Error _, (Far_place | A_place) -> ()
  | Error _, (No_picture | No_place) -> t.looked <- No_place
  | Ok place, _ ->
      let due = t.count.at ~t_ms:seen.t_ms in
      if Maps.near_the_count due place || t.misses = 0 then t.looked <- A_place
      else t.looked <- Far_place

let tell_tilt t { maps; seen; _ } =
  match (t.led, Maps.tilt ~maps seen) with
  | Some { estimate; _ }, Some tilt ->
      estimate := Estimate.tilt_read !estimate ~taken_ms:seen.t_ms tilt
  | _ -> ()

let keep t ~read_ms (seen : Wire.Camera_place.t) =
  let maps = t.asked in
  let place = Maps.place ~maps seen in
  let covered = Maps.covered t.maps (t.count.at ~t_ms:seen.t_ms) in
  let reading = { maps; seen; read_ms; place; covered } in
  t.newest <- Some reading;
  Result.iter
    (fun place -> t.shown <- Some { taken_ms = seen.t_ms; read_ms; place })
    place;
  looked t reading;
  tell_tilt t reading

let is_new t (seen : Wire.Camera_place.t) =
  Option.fold ~none:true ~some:(fun r -> r.seen.seq <> seen.seq) t.newest

let saw t (m : Effects.measurements) =
  match Effects.probe m id with
  | Some (Wire.Camera_place seen) when is_new t seen ->
      keep t ~read_ms:m.t_ms seen
  | _ -> ()

let newest t m =
  saw t m;
  t.newest

let newest_place t m =
  saw t m;
  t.shown

(* A read of six maps takes well under a second. *)
let battle_look_ms = 1_500

let tell_battle's t ({ place; _ } : Belief.picture) =
  t.log
    (Printf.sprintf "place in the battle: right %.2f ahead %.2f turn %.1f"
       place.x place.y place.heading);
  place

(* The count ran on while the battle opened, so the maps behind it too. *)
let look_at_menu t estimate =
  let t_ms = Effects.now () in
  let due = Estimate.at estimate ~t_ms in
  hold_maps t (Maps.after_misses t.maps due ~course:due.heading ~misses:1);
  let since (picture : Belief.picture) = picture.taken_ms > t_ms in
  let shows m = Option.fold ~none:false ~some:since (newest_place t m) in
  match Effects.await ~timeout_ms:battle_look_ms shows with
  | Holds _ -> Option.map (tell_battle's t) t.shown
  | Timeout ->
      t.log "place in the battle: none read";
      None

(* The flee sets the player down further on than most of the maps behind reach,
   so the maps ahead come first after it (Place_maps.after_misses). *)
let ahead_first = 2

let look_in_battle t estimate =
  if not t.at_menu then None
  else
    let place = look_at_menu t estimate in
    if Option.is_some place then (
      t.misses <- ahead_first;
      t.looked <- No_picture);
    place

let not_yet ~t_ms:_ = None

let leading t estimate f =
  t.led <- Some { estimate; course = not_yet; downhill = false };
  let ended = f () in
  t.led <- None;
  ended

let leads t (walk : Sv_dodging.Frame_listener.walk) =
  Option.fold ~none:false
    ~some:(fun (led : Sv_dodging.Frame_listener.walk) ->
      led.estimate == walk.estimate)
    t.led

let choose_for_the_led t walk =
  if leads t walk then t.led <- Some walk;
  Option.iter
    (fun { Sv_dodging.Frame_listener.estimate; course; _ } ->
      choose_maps t { at = (fun ~t_ms -> Estimate.at !estimate ~t_ms); course })
    t.led

let saw_frame t m =
  t.at_menu <- Option.is_some (Sv_readers.Battle_menu.read m);
  saw t m

let listener t : Sv_dodging.Frame_listener.t =
  {
    probes = (fun () -> []);
    begins = choose_for_the_led t;
    saw = saw_frame t;
    ended = ignore;
  }
