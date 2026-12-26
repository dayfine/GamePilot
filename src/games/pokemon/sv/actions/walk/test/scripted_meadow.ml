module WT = Sv_walk.Walk_and_talk
module Walk = Sv_rules.Walk_args
module Camera = Sv_walk.Overworld_camera

type point = { north : float; east : float }
type wild = { from : point; speed : float; wakes_ms : float; companion : bool }
type played = { at_ms : float; left : float * float; right : float * float }
type rock = { near : float; far : float; left : float; right : float }
type running = { mutable queue : Wire.command list; mutable into_ms : float }

type t = {
  mutable t_ms : float;
  mutable player : point;
  mutable camera_deg : float;
  mutable tilt : float;
  mutable others : (wild * point) list;
  running : running;
  mutable frames : int;
  mutable menu : bool;
  mutable talk : bool;
  mutable gone : bool;
  mutable nearest : float;
  mutable played : played list;
  mutable calls : (float * Wire.call) list;
  mutable lines : string list;
  mutable held : Wire.probe_spec list;
  each_frame : t -> unit;
  swap_ms : float;
  due : Session.event Queue.t;
  mutable starting : (float * Wire.command list) option;
  rock : rock option;
  mutable moved_ms : float;
  mutable read_from : float;
  search : t -> Wire.probe_spec -> Wire.probe_result;
}

let frame_ms = 10.
let usual_tilt = 24.
let ms_per_s = 1000.

let make ?(others = []) ?(swap_ms = 60.) ?rock ?(tilt = usual_tilt)
    ?(search = fun _ _ -> Wire.Other `Null) each_frame =
  {
    t_ms = 0.;
    player = { north = 0.; east = 0. };
    camera_deg = 0.;
    tilt;
    others = List.map (fun w -> (w, w.from)) others;
    running = { queue = []; into_ms = 0. };
    frames = 0;
    menu = false;
    talk = false;
    gone = false;
    nearest = infinity;
    played = [];
    calls = [];
    lines = [];
    held = [];
    each_frame;
    swap_ms;
    due = Queue.create ();
    starting = None;
    rock;
    moved_ms = 0.;
    read_from = 0.;
    search;
  }

(* {1 The game} *)

let pair = Option.fold ~none:(0., 0.) ~some:(fun s -> (s : Wire.stick :> _ * _))

let sticks m =
  match m.running.queue with
  | Press { left_stick; right_stick; _ } :: _ ->
      (pair left_stick, pair right_stick)
  | _ -> ((0., 0.), (0., 0.))

let length_ms : Wire.command -> int = function
  | Press { hold_ms; cooldown_ms; _ } -> hold_ms + cooldown_ms
  | Wait { wait_ms } -> wait_ms

let apart a b = Float.hypot (a.north -. b.north) (a.east -. b.east)

let toward from goal ~by =
  let d = apart from goal in
  if d <= by then goal
  else
    {
      north = from.north +. ((goal.north -. from.north) *. by /. d);
      east = from.east +. ((goal.east -. from.east) *. by /. d);
    }

(* The camera turns as the walk's own reckoning has it. *)
let pushed right_stick : Walk.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms = 1000; jump = false; dash = false }

let camera_turn right_stick =
  Sv_nav.Recorded_path.camera_turn ~yaw:Sv_rules.camera_yaw
    [ pushed right_stick ]
    ~from_ms:0. ~to_ms:frame_ms

let camera_tilt ~tilt right_stick =
  Sv_nav.Camera_pushes.tilted
    [ pushed right_stick ]
    { from_ms = 0.; until_ms = frame_ms }
    ~tilt

let in_rock m at =
  match m.rock with
  | None -> false
  | Some r ->
      at.north > r.near && at.north < r.far && at.east > r.left
      && at.east < r.right

let ran m (x, y) =
  if Float.hypot x y > 0.2 then
    let a = Camera.radians m.camera_deg +. Float.atan2 x y in
    let s = frame_ms /. ms_per_s in
    let to_ =
      {
        north = m.player.north +. (s *. cos a);
        east = m.player.east +. (s *. sin a);
      }
    in
    if not (in_rock m to_) then (
      m.player <- to_;
      m.moved_ms <- m.t_ms)

let others_move m =
  let step (w, at) =
    if m.t_ms < w.wakes_ms then (w, at)
    else (w, toward at m.player ~by:(w.speed *. frame_ms /. ms_per_s))
  in
  m.others <- List.map step m.others;
  List.iter
    (fun (w, at) ->
      if not w.companion then
        m.nearest <- Float.min m.nearest (apart at m.player))
    m.others

let batch_step m =
  m.running.into_ms <- m.running.into_ms +. frame_ms;
  match m.running.queue with
  | c :: rest when m.running.into_ms >= float_of_int (length_ms c) ->
      m.running.queue <- rest;
      m.running.into_ms <- 0.;
      if rest = [] then
        Queue.push
          (Session.Message
             (Wire.Notification
                (Wire.Batch_done
                   { batch_id = "b"; seq = m.frames; t_ms = m.t_ms +. frame_ms })))
          m.due
  | _ -> ()

let start_due m =
  match m.starting with
  | Some (at, commands) when m.t_ms >= at ->
      m.starting <- None;
      m.running.queue <- commands;
      m.running.into_ms <- 0.
  | _ -> ()

let step m =
  start_due m;
  let left, right = sticks m in
  m.played <- { at_ms = m.t_ms; left; right } :: m.played;
  let away = m.menu || m.gone in
  if not away then ran m left;
  m.camera_deg <- m.camera_deg +. camera_turn right;
  m.tilt <- m.tilt +. camera_tilt ~tilt:m.tilt right;
  batch_step m;
  m.t_ms <- m.t_ms +. frame_ms;
  if not away then others_move m

let let_go_ms ?(until = infinity) m =
  let let_go (p : played) = Float.hypot (fst p.left) (snd p.left) < 0.5 in
  let rec from_push = function
    | p :: rest when let_go p -> from_push rest
    | l -> l
  in
  let ran = List.filter (fun p -> p.at_ms < until) m.played in
  from_push (List.rev (from_push ran))
  |> List.filter let_go
  |> List.map (fun p -> p.at_ms)

(* A wild battle's opening from [at] on: the overworld goes, the menu comes
   after [opening_ms]. Asked each frame. *)
let opens_a_battle ?(opening_ms = 4_900.) ~at m =
  let now ms = m.t_ms >= ms && m.t_ms < ms +. frame_ms in
  if now at then m.gone <- true;
  if now (at +. opening_ms) then (
    m.gone <- false;
    m.menu <- true)

(* {1 The pictures} *)

let focal = Sv_rules.Camera_focal.full_hd_px

let shown m at =
  let view = Sv_walk.Tilted_camera.view ~tilt:m.tilt in
  let a = Camera.radians m.camera_deg and p = Camera.radians m.tilt in
  let north = at.north -. m.player.north and east = at.east -. m.player.east in
  let ahead = (north *. cos a) +. (east *. sin a) +. view.behind
  and side = (east *. cos a) -. (north *. sin a) in
  let depth = (ahead *. cos p) +. (view.height *. sin p) in
  let x = 960. +. (focal *. side /. depth) in
  if ahead <= 0.1 || depth <= 0.1 || x < 20. || x > 1900. then None
  else
    let dip = Float.atan2 view.height ahead -. p in
    let feet = 540. +. (focal *. tan dip) and tall = focal *. 0.2 /. depth in
    if feet > 1060. then None else Some (x, feet, tall)

let blob filter ~x ~y ~w ~h : Wire.Blob_find.blob =
  {
    filter;
    x;
    y;
    w;
    h;
    fill = 0.8;
    stray = None;
    score = None;
    overlap = None;
    ground = Some 0.85;
  }

(* A Girafarig's body is warm; a companion is a red pack over vivid blue
   trousers. *)
let body w (x, feet, tall) =
  let x = x -. (tall /. 2.) and top = feet -. tall in
  if w.companion then
    let h = tall /. 2. and w = tall /. 2. in
    [ blob 1 ~x ~y:top ~w ~h; blob 3 ~x ~y:(top +. h) ~w ~h ]
  else [ blob 0 ~x ~y:top ~w:tall ~h:tall ]

let black : Wire.rgb = { r = 0.; g = 0.; b = 0. }

let menu_row m id : Wire.probe_result =
  let mean : Wire.rgb =
    if not m.menu then black
    else if id = Sv_readers.Battle_menu.row_id 3 then
      { r = 230.; g = 190.; b = 10. }
    else { r = 30.; g = 50.; b = 90. }
  in
  Color_stats { mean; stddev = black }

(* All grass. *)
let grass (box : Wire.box) =
  blob 0 ~x:(box.x *. 1920.) ~y:(box.y *. 1080.) ~w:(box.w *. 1920.)
    ~h:(box.h *. 1080.)

(* The meadow ends at the horizon. *)
let below_the_horizon m (box : Wire.box) =
  let row = 540. -. (focal *. tan (Camera.radians m.tilt)) in
  let y = Float.max 0. (row /. 1080.) in
  { box with y; h = box.y +. box.h -. y }

(* The ground runs by while the player runs, is matched for sure while it stands,
   and is not read for 0.2 s from when the probe is turned on. *)
let flow_warm_up_ms = 200.

let ground_motion m : Wire.probe_result =
  let read = m.t_ms -. m.read_from >= flow_warm_up_ms
  and runs = m.t_ms -. m.moved_ms < 30. in
  Motion_flow
    {
      dx = 0.;
      dy = 0.;
      speed = (if runs then 0.04 else 0.);
      div = 0.;
      response = (if runs then 0.2 else 1.);
      dt_ms = (if read then 200. else 0.);
      coherence = 1.;
      cells = None;
    }

let result m (p : Wire.probe_spec) : Wire.probe_result =
  let is_ground = String.starts_with ~prefix:"sv.walkable_ground" p.id in
  let is_far_grass = String.starts_with ~prefix:"sv.grass_edge" p.id in
  if p.kind = "core.color_stats@1" then menu_row m p.id
  else if p.id = "sv.standout_pokemon" then
    let one (w, at) = Option.fold ~none:[] ~some:(body w) (shown m at) in
    Find { blobs = List.concat_map one m.others }
  else if is_far_grass then
    Find { blobs = [ grass (below_the_horizon m p.box) ] }
  else if p.kind = "core.find@1" then
    Find { blobs = (if is_ground then [ grass p.box ] else []) }
  else if p.kind = "core.motion_flow@1" then ground_motion m
  else if Option.is_some p.camera_place then m.search m p
  else Other `Null

let pictures m =
  List.map (fun (p : Wire.probe_spec) -> (p.id, result m p)) m.held

let hello =
  {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]}|}

let ids_text ids = String.concat "," (List.map (Printf.sprintf "%S") ids)

let answer m = function
  | Wire.Hello _ -> hello
  | Wire.Submit { batch_id; _ } ->
      Printf.sprintf {|{"batch_id":%S,"start_seq":%d}|} batch_id (m.frames + 1)
  | Wire.Cancel_then _ | Wire.Cancel ->
      Printf.sprintf {|{"released_seq":%d}|} m.frames
  | Wire.Subscribe specs ->
      Printf.sprintf {|{"subscribed":[%s]}|}
        (ids_text (List.map (fun (p : Wire.probe_spec) -> p.id) specs))
  | Wire.Unsubscribe ids ->
      Printf.sprintf {|{"unsubscribed":[%s]}|} (ids_text ids)
  | Wire.Upload_point_map { points; _ } ->
      Yojson.Safe.to_string (Wire.json_of_upload_point_map_result points)
  | _ -> "{}"

let presses_a =
  List.exists (function
    | Wire.Press { buttons; _ } -> List.mem Wire.A buttons
    | Wait _ -> false)

let obey m = function
  | Wire.Submit { commands; _ } ->
      if m.menu && presses_a commands then m.menu <- false;
      m.running.queue <- commands;
      m.running.into_ms <- 0.
  | Wire.Cancel_then { commands; _ } ->
      m.starting <- Some (m.t_ms +. m.swap_ms, commands)
  | Wire.Cancel -> m.running.queue <- []
  | Wire.Subscribe specs ->
      let flows (p : Wire.probe_spec) = p.kind = "core.motion_flow@1" in
      if List.exists flows specs then m.read_from <- m.t_ms;
      let same (p : Wire.probe_spec) =
        List.exists (fun (q : Wire.probe_spec) -> q.id = p.id) specs
      in
      m.held <- List.filter (fun p -> not (same p)) m.held @ specs
  | Wire.Unsubscribe ids ->
      let kept (p : Wire.probe_spec) = not (List.mem p.id ids) in
      m.held <- List.filter kept m.held
  | _ -> ()

let transport m =
  let batch = ref "" in
  let send = function
    | Wire.Request { id; call } ->
        m.calls <- (m.t_ms, call) :: m.calls;
        obey m call;
        (match call with
        | Submit { batch_id; _ } | Cancel_then { batch_id; _ } ->
            batch := batch_id
        | _ -> ());
        let outcome = Ok (Yojson.Safe.from_string (answer m call)) in
        Queue.push (Session.Message (Wire.Response { id; outcome })) m.due
    | _ -> ()
  in
  let named = function
    | Session.Message (Wire.Notification (Wire.Batch_done d)) ->
        Session.Message
          (Wire.Notification (Wire.Batch_done { d with batch_id = !batch }))
    | event -> event
  in
  let frame () =
    step m;
    m.frames <- m.frames + 1;
    m.each_frame m;
    let frame : Wire.frame =
      { seq = m.frames; t_ms = m.t_ms; probes = pictures m }
    in
    Session.Message (Wire.Notification (Wire.Frame { load = 0; frame }))
  in
  let recv () =
    match Queue.take_opt m.due with Some e -> named e | None -> frame ()
  in
  { Session.send; recv; wall_ms = (fun () -> 0.) }

(* {1 The walk} *)

let screen m : WT.screen =
  {
    WT.nothing with
    overworld = not (m.menu || m.gone);
    dialog = (if m.talk then Finished else No_dialog);
    grey_box = m.talk;
  }

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let level_screen m : Sv_actions.Battle_level_up_steps.screen =
  {
    scene = Not_shown;
    dialog = (if m.talk then Finished else No_dialog);
    yes_no = false;
    choice = Not_shown;
    forget_cursor = None;
  }

let unread what _ = OUnit2.assert_failure ("unexpected " ^ what)

let game_steps ?place_log ?(with_way = fun ~route:_ _ -> unread "way" ()) m :
    WT.game_steps =
  let submit cs = ignore (Effects.submit cs : Wire.batch_done) in
  (* As a console run logs: its own lines, and the watch page by an effect. *)
  let log = Watch_report.log (fun line -> m.lines <- line :: m.lines) in
  {
    read_screen = (fun () -> screen m);
    read_position = (fun ~map:_ ~last:_ -> unread "position read" ());
    read_map_position = (fun ~map:_ ~around:_ -> None);
    read_north_by_map = (fun () -> None);
    read_battle_slot = (fun () -> if m.menu then Some 3 else None);
    read_move_slot = (fun () -> None);
    read_next_pokemon_prompt = (fun () -> None);
    level_up =
      Sv_actions.Battle_level_up_steps.make
        ~read_screen:(fun () -> level_screen m)
        ~submit ~now:Effects.now ~log;
    read_pokecenter_icons = (fun () -> []);
    read_fast_travel_icons = (fun () -> []);
    read_map_window = (fun () -> None);
    read_ride = (fun () -> None);
    read_orthworm = unread "Orthworm read";
    read_gym_icon = unread "Gym icon read";
    read_objective_marker = unread "objective marker read";
    read_wild_ball = unread "ball button read";
    read_talk_menu = unread "talk menu read";
    move_to_lead_card = unread "menu cursor";
    read_lead_fainted = (fun () -> unread "lead card read" ());
    last_flee = (fun () -> None);
    record_flee = ignore;
    minimap_unlocked = (fun () -> false);
    record_minimap_unlocked = ignore;
    submit;
    queue = submit;
    wait_until = ignore;
    race = (fun _ ~stop:_ -> unread "race" ());
    race_battle = (fun _ ~stop:_ -> unread "race that does not dodge" ());
    race_dodging =
      (fun cs ->
        Sv_walk.Live_dodge_race.race ?place_log ~picture
          ~screen_of:(fun _ -> screen m)
          cs);
    on_land = (fun ~map:_ _ -> None);
    with_way;
    race_corridor = (fun _ ~stop:_ -> unread "race_corridor" ());
    now = Effects.now;
    log;
  }

let plays steps (walk : Walk.t) =
  WT.walk steps ~name:"w" ~from:(Sv_walk.Travel_change.Known On_foot)
    ~ends_on_foot:false walk
  |> Result.map ignore
  |> Result.map_error (fun (c : Engine_run.Failure.cause) ->
         c.code ^ ": " ^ c.detail)

let walk ?until m ~wild moves =
  Session.run (transport m) (fun () ->
      plays (game_steps m)
        { Walk.default with wild; path = Timed_sticks moves; until })

let walks_route ~maps ~routes m route =
  let log line = m.lines <- line :: m.lines in
  Session.run (transport m) @@ fun () ->
  Sv_walk.Live_place_log.holding ~picture ~log maps @@ fun place_log ->
  let with_way =
    Sv_walk.Live_place_route.with_way ~picture ~place_log ~routes ~log
  in
  plays
    (game_steps ?place_log ~with_way m)
    { Walk.default with wild = Flee_and_go; path = Way_from { route } }

let asks_its_way m source moves =
  Session.run (transport m) (fun () ->
      Sv_walk.Timed_sticks_walk.asking (game_steps m) ~name:"w"
        ~wild:Flee_and_go source moves
      |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))
