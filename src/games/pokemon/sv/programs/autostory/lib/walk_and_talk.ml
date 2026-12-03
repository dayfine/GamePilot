module Input = Story_input

type screen = {
  menu_open : bool;
  dialog : Sv_readers.Dialog_box.t;
  overworld : bool;
  map : bool;
  north : float option;
}

let nothing =
  {
    menu_open = false;
    dialog = No_dialog;
    overworld = false;
    map = false;
    north = None;
  }

type game_steps = {
  read_screen : unit -> screen;
  read_position :
    map:string ->
    (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result;
  read_battle_slot : unit -> int option;
  submit : Wire.command list -> unit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

module Walk = Sv_rules.Walk_args

let failed ~name kind message =
  Engine_run.Failure.cause kind
    ("SV " ^ name ^ ": " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps ~name line = steps.log ("SV " ^ name ^ ": " ^ line)

let menu_steps steps ~name : Overworld_menu.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { overworld = s.overworld; menu_open = s.menu_open; map = s.map });
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

let walk_steps steps ~name : Story_walk.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { dialog = s.dialog <> No_dialog; overworld = s.overworld });
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
  }

let turn_steps steps ~name : Camera_turn.game_steps =
  {
    read_north = (fun () -> (steps.read_screen ()).north);
    submit = steps.submit;
    unlock_minimap =
      (fun () -> Overworld_menu.unlock_minimap (menu_steps steps ~name));
    log = steps.log;
  }

let walk_release_ms = 400
let door_limit_ms = 20_000
let mash_limit_ms = 360_000

(* A leg's walk can reach the talk early (a cutscene or a dialog, the minimap
   gone): the legs left are skipped. *)
let talk_started steps =
  let s = steps.read_screen () in
  s.dialog <> No_dialog || not s.overworld

let flee_steps steps ~name : Wild_flee.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { dialog = s.dialog <> No_dialog; overworld = s.overworld });
    read_battle_slot = steps.read_battle_slot;
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

let check_interrupt steps ~name ~ride ~expect_talk () =
  Wild_flee.check_interrupt (flee_steps steps ~name) ~ride ~expect_talk ()

let walk_forward steps ~hold_ms =
  if hold_ms > 0 then
    Input.stick_with steps.submit (0., 1.) ~hold_ms ~release_ms:walk_release_ms

let map_walk_steps steps ~name ~map ~ride ~expect_talk : Map_walk.game_steps =
  {
    read_position = (fun () -> steps.read_position ~map);
    check_interrupt = check_interrupt steps ~name ~ride ~expect_talk;
    face =
      (fun ~heading_deg ->
        Camera_turn.face (turn_steps steps ~name) ~heading_deg);
    walk_forward = walk_forward steps;
    wait_ms = (fun ms -> Input.wait steps.submit ms);
    log = steps.log;
  }

let to_stick_method : Walk.move_method -> Stick_walk.Move_method.t = function
  | Walk -> Walk
  | Run -> Run
  | Ride -> Ride
  | Ride_dash -> Ride_dash
  | Glide -> Glide
  | Fly -> Fly

let to_stick_waypoint (w : Walk.waypoint) : Stick_walk.Map_leg.waypoint =
  {
    name = w.name;
    pin = { x = w.pin.x; y = w.pin.y };
    stop_radius = w.stop_radius;
  }

let indoor_release_ms = 800

let play_stick steps ({ x; y; hold_ms } : Walk.stick_move) =
  if hold_ms > 0 then
    Input.stick_with steps.submit (x, y) ~hold_ms ~release_ms:indoor_release_ms

let rec play_rest ~stop ~on_stop step = function
  | [] -> Ok ()
  | _ :: _ when stop () ->
      on_stop ();
      Ok ()
  | x :: xs ->
      let* () = step x in
      play_rest ~stop ~on_stop step xs

let play_sequence ~stop ~on_stop step = function
  | [] -> Ok ()
  | first :: rest ->
      let* () = step first in
      play_rest ~stop ~on_stop step rest

let play_sticks steps ~name moves =
  play_sequence
    ~stop:(fun () -> (steps.read_screen ()).dialog <> No_dialog)
    ~on_stop:(fun () ->
      log steps ~name "reached the talk; the sticks left are skipped.")
    (fun m ->
      play_stick steps m;
      Ok ())
    moves

let is_ride : Walk.move_method -> bool = function
  | Ride | Ride_dash -> true
  | Walk | Run | Glide | Fly -> false

let max_wild_flees = 3

let try_flee steps ~name =
  if (steps.read_screen ()).overworld then false
  else
    match check_interrupt steps ~name ~ride:true ~expect_talk:false () with
    | Ok Map_walk.Fled -> true
    | _ -> false

let rec retry_on_wild_battle steps ~name ~flees_left f =
  match f () with
  | Ok () -> Ok ()
  | Error _ as err ->
      if flees_left > 0 && try_flee steps ~name then
        retry_on_wild_battle steps ~name ~flees_left:(flees_left - 1) f
      else err

let play_leg steps ~name ({ angle_deg; walk_ms } : Walk.leg) =
  let* () =
    retry_on_wild_battle steps ~name ~flees_left:max_wild_flees (fun () ->
        Camera_turn.face (turn_steps steps ~name) ~heading_deg:angle_deg)
  in
  if walk_ms > 0 then
    Input.stick_with steps.submit (0., 1.) ~hold_ms:walk_ms
      ~release_ms:walk_release_ms;
  Ok ()

let play_legs steps ~name legs =
  play_sequence
    ~stop:(fun () -> talk_started steps)
    ~on_stop:(fun () ->
      log steps ~name "reached the talk; the legs left are skipped.")
    (play_leg steps ~name) legs

let play_path steps ~name ~has_until = function
  | Walk.Legs legs -> play_legs steps ~name legs
  | Walk.Route { map; by; waypoints } ->
      let ride = is_ride by in
      Map_walk.walk_route
        (map_walk_steps steps ~name ~map ~ride
           ~expect_talk:(has_until || not ride))
        ~name ~by:(to_stick_method by)
        (List.map to_stick_waypoint waypoints)
  | Walk.Sticks moves -> play_sticks steps ~name moves

let race_story steps cs ~stop =
  steps.race cs ~stop:(fun (s : screen) ->
      stop
        Story_walk.{ dialog = s.dialog <> No_dialog; overworld = s.overworld })

let finish_dialog_race steps ~name ~mode ~stick =
  let step () =
    Story_walk.race_until_dialog ~stick ~race:(race_story steps)
      (walk_steps steps ~name) mode ~limit_ms:door_limit_ms
  in
  let* () = retry_on_wild_battle steps ~name ~flees_left:max_wild_flees step in
  log steps ~name "a dialog box: the talk starts.";
  Ok ()

let finish_walk steps ~name = function
  | None -> Ok ()
  | Some (Walk.Dialog mode) ->
      let* () =
        Story_walk.until_dialog (walk_steps steps ~name) mode
          ~limit_ms:door_limit_ms
      in
      log steps ~name "a dialog box: the talk starts.";
      Ok ()
  | Some (Walk.Dialog_race { mode; stick }) ->
      finish_dialog_race steps ~name ~mode ~stick
  | Some Walk.Enter_door ->
      let* () =
        Story_walk.enter_door ~race:(race_story steps) (walk_steps steps ~name)
      in
      log steps ~name "entered door (minimap gone).";
      Ok ()

let walk steps ~name ({ path; until } : Walk.t) =
  let* () = play_path steps ~name ~has_until:(Option.is_some until) path in
  finish_walk steps ~name until

let wire_button : Sv_rules.Action.button -> Wire.button = function
  | A -> Wire.A
  | B -> Wire.B
  | X -> Wire.X
  | Y -> Wire.Y
  | L -> Wire.L
  | R -> Wire.R
  | Plus -> Wire.Plus
  | Minus -> Wire.Minus
  | Up -> Wire.Up
  | Down -> Wire.Down
  | Left -> Wire.Left
  | Right -> Wire.Right

let mash_until_overworld steps ~name ~button ~b_after_a =
  let* () =
    Story_walk.mash_until_overworld ~button:(wire_button button) ~b_after_a
      (walk_steps steps ~name) ~limit_ms:mash_limit_ms
  in
  log steps ~name "back in the overworld.";
  Ok ()

let press_hold_ms = 160

let press_button steps ~button ~count ~wait_ms =
  let b = wire_button button in
  let cmds =
    List.init count (fun _ ->
        Wire.press ~hold_ms:press_hold_ms ~cooldown_ms:wait_ms [ b ])
  in
  steps.submit cmds;
  Ok ()

let mash_button steps ~button ~duration_ms ~wait_ms =
  let b = wire_button button in
  Input.mash steps.submit b duration_ms;
  if wait_ms > 0 then Input.wait steps.submit wait_ms;
  Ok ()

let open_menu steps ~name = Overworld_menu.open_menu (menu_steps steps ~name)

let fly steps ~name ~zoom ~x ~y ~hold_ms =
  Overworld_menu.fly (menu_steps steps ~name) ~zoom ~x ~y ~hold_ms

let olive_steps steps ~name : Olive_roll.game_steps =
  {
    read_olive =
      (fun () -> Option.bind (Effects.read ()) Sv_readers.Olive_detector.read);
    read_overworld = (fun () -> (steps.read_screen ()).overworld);
    face =
      (fun ~heading_deg ->
        Camera_turn.face (turn_steps steps ~name) ~heading_deg);
    submit = steps.submit;
    log = steps.log;
  }

let olive_roll steps ~picture ~name =
  Effects.with_probes (Sv_readers.Olive_detector.probes ~picture) (fun () ->
      Olive_course.run (olive_steps steps ~name))
