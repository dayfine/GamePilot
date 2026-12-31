module WT = Sv_walk.Walk_and_talk
module Walk = Sv_rules.Walk_args
module World = Sv_overworld_sim.Sim_world
module Camera = Sv_overworld_sim.Sim_camera
module Plane = Sv_overworld_sim.Sim_geometry

type played = { at_ms : float; left : float * float; right : float * float }
type rock = { near : float; far : float; left : float; right : float }

let boulder = { near = 3.; far = 3.8; left = -0.5; right = 0.5 }

type running = { mutable queue : Wire.command list; mutable into_ms : float }

type t = {
  world : World.t;
  swap_ms : int;
  lag_ms : float;
  falls_deg : float;
  mutable shown : (float * Wire.Blob_find.blob list) list;
  running : running;
  mutable frames : int;
  mutable menu : bool;
  mutable talk : bool;
  mutable teal : bool;
  mutable gone : bool;
  mutable nearest : float;
  mutable played : played list;
  mutable calls : (float * Wire.call) list;
  mutable lines : string list;
  mutable held : Wire.probe_spec list;
  each_frame : t -> unit;
  due : Session.event Queue.t;
  mutable late : (float * (unit -> unit)) option;
  mutable read_from : float;
  mutable shifts_from : float;
  search : t -> Wire.probe_spec -> Wire.probe_result;
  grass_ahead : t -> bool;
}

let frame_ms = 10.
let delays = Sv_motion.Loop_delays.on_console

let hazard { near; far; left; right } : World.hazard =
  let corner x y : World.vec = { x; y } in
  let first = corner left near in
  let points =
    [ first; corner right near; corner right far; corner left far; first ]
  in
  { id = "rock"; what = Rock; points }

let make ?(others = []) ?(swap_ms = delays.swap_ms)
    ?(lag_ms = delays.picture_lag_ms) ?rock ?tilt ?(falls_deg = 0.)
    ?(search = fun _ _ -> Wire.Other `Null) ?(grass_ahead = fun _ -> true)
    ?surface each_frame =
  let hazards = List.map hazard (Option.to_list rock) in
  {
    world = World.make ?tilt ~hazards ?surface others;
    swap_ms;
    lag_ms;
    falls_deg;
    shown = [];
    running = { queue = []; into_ms = 0. };
    frames = 0;
    menu = false;
    talk = false;
    teal = false;
    gone = false;
    nearest = infinity;
    played = [];
    calls = [];
    lines = [];
    held = [];
    each_frame;
    due = Queue.create ();
    late = None;
    read_from = 0.;
    shifts_from = 0.;
    search;
    grass_ahead;
  }

let attacker ?(kind = World.Herd) ?(from = { World.x = 0.1; y = 4. })
    ?(speed = 0.3) () =
  let motion = World.Home { from_ms = 1_500.; until_ms = infinity; speed } in
  World.thing ~motion "attacker" kind from

(* {1 The daemon's batches} *)

let pair = Option.fold ~none:(0., 0.) ~some:(fun s -> (s : Wire.stick :> _ * _))

let sticks m =
  match m.running.queue with
  | Press { left_stick; right_stick; _ } :: _ ->
      (pair left_stick, pair right_stick)
  | _ -> ((0., 0.), (0., 0.))

let length_ms : Wire.command -> int = function
  | Press { hold_ms; cooldown_ms; _ } -> hold_ms + cooldown_ms
  | Wait { wait_ms } -> wait_ms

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
                   {
                     batch_id = "b";
                     seq = m.frames;
                     t_ms = m.world.t_ms +. frame_ms;
                   })))
          m.due
  | _ -> ()

let start m commands =
  m.running.queue <- commands;
  m.running.into_ms <- 0.

let step m =
  let left, right = sticks m in
  m.played <- { at_ms = m.world.t_ms; left; right } :: m.played;
  batch_step m;
  if m.menu || m.gone then World.hold m.world ~right ~dt_ms:frame_ms
  else (
    World.step m.world ~left ~right ~dt_ms:frame_ms;
    m.nearest <-
      Float.min m.nearest (Sv_overworld_sim.Sim_steering.nearest_wild m.world))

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
let battle_opening_ms = 4_900.

let opens_a_battle ?(opening_ms = battle_opening_ms) ~at m =
  let now ms = m.world.t_ms >= ms && m.world.t_ms < ms +. frame_ms in
  if now at then m.gone <- true;
  if now (at +. opening_ms) then (
    m.gone <- false;
    m.menu <- true)

(* {1 The pictures} *)

(* Where the camera stands is measured, once, for the walk and for the world. *)
let shown m (thing : World.thing) =
  let camera = m.world.camera in
  let { Sv_walk_live.Tilted_camera.behind; height; _ } =
    Sv_walk_live.Tilted_camera.view ~tilt:camera.tilt
  in
  let size = World.size thing.kind and player = m.world.player in
  let ahead = Plane.(dot (sub thing.at player) (dir camera.heading)) in
  let lower = ahead *. tan (Plane.radians m.falls_deg) in
  Camera.shown camera { behind; height } ~player ~at:thing.at
    { size with base = size.base -. lower }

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
let body m (thing : World.thing) =
  let blobs ({ left = x; top; w; h } : Camera.box) =
    match thing.kind with
    | Companion -> [ blob 1 ~x ~y:(top -. h) ~w ~h; blob 3 ~x ~y:top ~w ~h ]
    | Herd | Pale | Item -> [ blob 0 ~x ~y:top ~w ~h ]
  in
  Option.fold ~none:[] ~some:blobs (shown m thing)

(* The bodies of the latest picture that is late enough, and those after it. *)
let look_at_the_bodies m =
  let now = m.world.t_ms in
  let rec upto_late = function
    | ((at_ms, _) as last) :: _ when at_ms <= now -. m.lag_ms -> [ last ]
    | later :: rest -> later :: upto_late rest
    | [] -> []
  in
  m.shown <-
    upto_late ((now, List.concat_map (body m) m.world.things) :: m.shown)

let bodies m =
  match List.rev m.shown with
  | (at_ms, blobs) :: _ when at_ms <= m.world.t_ms -. m.lag_ms -> blobs
  | _ -> []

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
  let y = Float.max 0. (Camera.horizon_row m.world.camera /. 1080.) in
  { box with y; h = box.y +. box.h -. y }

(* The ground runs by while the player runs, is matched for sure while it stands,
   and is not read for 0.2 s from when the probe is turned on. *)
let flow_warm_up_ms = 200.

let ground_motion m : Wire.probe_result =
  let read = m.world.t_ms -. m.read_from >= flow_warm_up_ms
  and runs = m.world.t_ms -. m.world.moved_ms < 30. in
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
  let is_grass_ahead = String.starts_with ~prefix:"sv.grass_ahead" p.id in
  let is_far_grass = String.starts_with ~prefix:"sv.grass_edge" p.id in
  if p.kind = "core.color_stats@1" then menu_row m p.id
  else if p.id = "sv.overworld_ball" then
    let fraction = if m.menu || m.gone then 0. else 0.2 in
    Color_count { fraction; mean = None }
  else if p.id = "sv.standout_pokemon" then Find { blobs = bodies m }
  else if is_far_grass then
    Find { blobs = [ grass (below_the_horizon m p.box) ] }
  else if p.kind = "core.find@1" then
    let green = is_ground || (is_grass_ahead && m.grass_ahead m) in
    Find { blobs = (if green then [ grass p.box ] else []) }
  else if p.kind = "core.motion_flow@1" then ground_motion m
  else if Option.is_some p.camera_place then m.search m p
  else Other `Null

let is_shifts (p : Wire.probe_spec) = Option.is_some p.pixel_shifts

(* As on a console: it needs two pictures 200 ms apart, and time to compare. *)
let first_shifts_ms = 300.

let pictures m =
  let is_due p =
    (not (is_shifts p)) || m.world.t_ms -. m.shifts_from >= first_shifts_ms
  in
  List.filter is_due m.held
  |> List.map (fun (p : Wire.probe_spec) -> (p.id, result m p))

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
      start m commands
  | Wire.Cancel_then { commands; _ } -> start m commands
  | Wire.Cancel -> m.running.queue <- []
  | Wire.Subscribe specs ->
      let flows (p : Wire.probe_spec) = p.kind = "core.motion_flow@1" in
      if List.exists flows specs then m.read_from <- m.world.t_ms;
      if List.exists is_shifts specs then m.shifts_from <- m.world.t_ms;
      let same (p : Wire.probe_spec) =
        List.exists (fun (q : Wire.probe_spec) -> q.id = p.id) specs
      in
      m.held <- List.filter (fun p -> not (same p)) m.held @ specs
  | Wire.Unsubscribe ids ->
      let kept (p : Wire.probe_spec) = not (List.mem p.id ids) in
      m.held <- List.filter kept m.held
  | _ -> ()

(* On a console (171 swaps of a run's log) most of a swap goes by before the
   daemon is asked for the new sticks, while the walk plans them and asks for the
   pictures' probes anew; asked, it starts them at once. All of it is spent here
   on the answer to those probes: the old sticks run on, and the walk's batch
   begins when its sticks do. *)
let swaps m = function
  | Wire.Subscribe specs ->
      let menu = Sv_readers.Battle_menu.row_id 3 in
      m.running.queue <> []
      && List.exists (fun (p : Wire.probe_spec) -> p.id = menu) specs
  | _ -> false

let answered_late m =
  match m.late with
  | Some (at, answers) when m.world.t_ms >= at ->
      m.late <- None;
      answers ()
  | _ -> ()

let transport m =
  let batch = ref "" in
  let send = function
    | Wire.Request { id; call } ->
        m.calls <- (m.world.t_ms, call) :: m.calls;
        (match call with
        | Submit { batch_id; _ } | Cancel_then { batch_id; _ } ->
            batch := batch_id
        | _ -> ());
        let answers () =
          obey m call;
          let outcome = Ok (Yojson.Safe.from_string (answer m call)) in
          Queue.push (Session.Message (Wire.Response { id; outcome })) m.due
        in
        if swaps m call then
          let at = m.world.t_ms +. float_of_int m.swap_ms in
          m.late <- Some (at, answers)
        else answers ()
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
    answered_late m;
    look_at_the_bodies m;
    let frame : Wire.frame =
      { seq = m.frames; t_ms = m.world.t_ms; probes = pictures m }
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
    dialog =
      (if m.talk then Finished else if m.teal then Printing else No_dialog);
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

let game_steps ?(listeners = []) ?(with_way = fun ~route:_ _ -> unread "way" ())
    m : WT.game_steps =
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
    read_pokecenter_icons = (fun () -> Some []);
    read_fast_travel_icons = (fun () -> Some []);
    read_map_window = (fun () -> None);
    read_ride = (fun () -> None);
    read_orthworm = unread "Orthworm read";
    read_gym_icon = unread "Gym icon read";
    read_objective_marker = unread "objective marker read";
    read_wild_ball = unread "ball button read";
    read_talk_menu = unread "talk menu read";
    move_to_lead_card = unread "menu cursor";
    read_lead_card = (fun () -> unread "lead card read" ());
    last_flee = (fun () -> None);
    record_flee = ignore;
    minimap_unlocked = (fun () -> false);
    record_minimap_unlocked = ignore;
    delays;
    submit;
    queue = submit;
    wait_until = ignore;
    race =
      (fun cs ~stop ->
        match Effects.race cs ~stop:(fun _ -> stop (screen m)) with
        | Stopped _ -> true
        | Finished _ -> false);
    race_battle = (fun _ ~stop:_ -> unread "race that does not dodge" ());
    race_dodging =
      (let floor = ref Sv_walk_live.Settled_floor.start in
       fun cs ->
         Sv_walk_live.Live_dodge_race.race ~listeners ~picture
           ~screen_of:(fun _ -> screen m)
           ~floor cs);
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

let plays_route ?until ~listeners ~with_way m route =
  plays
    (game_steps ~listeners ~with_way m)
    {
      Walk.default with
      wild = Flee_and_go;
      path = Named_route { route };
      until;
    }

let walks_route ?until ~maps ~routes m route =
  let log line = m.lines <- line :: m.lines in
  Session.run (transport m) @@ fun () ->
  Sv_walk_live.Place_reader.holding ~delays ~picture ~log maps @@ fun reader ->
  Sv_walk_live.Live_place_log.beside reader ~log @@ fun listeners ->
  let legs = Sv_walk_live.Leg_log.make ~picture ~readers:[] ~log in
  let listeners = listeners @ [ Sv_walk_live.Leg_log.listener legs ] in
  let with_way =
    Sv_walk_live.Live_place_route.with_way ~delays ~picture ~reader ~legs
      ~routes ~log
  in
  plays_route ?until ~listeners ~with_way m route

let by_legs ~readers ~routes m =
  let log line = m.lines <- line :: m.lines in
  Sv_walk_live.Live_leg_route.make ~picture ~readers ~routes ~log

let walks_by_legs by_legs m route =
  let listeners = [ Sv_walk_live.Live_leg_route.listener by_legs ] in
  let with_way = Sv_walk_live.Live_leg_route.with_way by_legs ~delays in
  Session.run (transport m) @@ fun () ->
  plays_route ~listeners ~with_way m route

let runs_by ?(from = Sv_motion.Walk_pose.origin) m source stretch =
  let estimate =
    let tilt = Sv_place.Walk_estimate.lowered_tilt in
    let on_foot = Sv_motion.Motion.on_foot in
    ref (Sv_place.Walk_estimate.start delays on_foot ~tilt from)
  in
  Session.run (transport m) (fun () ->
      Sv_walk.Timed_sticks_walk.asking (game_steps m) ~name:"w" ~until:None
        ~wild:Flee_and_go source ~estimate stretch
      |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))

let asks_its_way ?(camera = fun _ ~start_ms:_ -> Sv_ways.Path_sticks.As_it_is) m
    ask moves =
  runs_by m (Scripted_source.source ~wish:camera ask) (Moves moves)

let ahead hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let above = Matchers.gt (module Matchers.Float_ord)
let below = Matchers.lt (module Matchers.Float_ord)

let dodges m =
  List.filter_map
    (fun line ->
      Scanf.sscanf_opt line "%_s@: Pokémon dodging: turning %d deg" Fun.id)
    m.lines
