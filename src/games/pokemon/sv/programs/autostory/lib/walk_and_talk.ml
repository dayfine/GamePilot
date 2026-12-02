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

let play_leg steps ~name ({ angle_deg; walk_ms } : Walk.leg) =
  let* () = Camera_turn.face (turn_steps steps ~name) ~heading_deg:angle_deg in
  if walk_ms > 0 then
    Input.stick_with steps.submit (0., 1.) ~hold_ms:walk_ms
      ~release_ms:walk_release_ms;
  Ok ()

(* The first leg always plays; each later one only while the talk has not
   started. *)
let play_legs steps ~name legs =
  let rec later = function
    | [] -> Ok ()
    | _ :: _ when talk_started steps ->
        log steps ~name "reached the talk; the legs left are skipped.";
        Ok ()
    | leg :: rest ->
        let* () = play_leg steps ~name leg in
        later rest
  in
  match legs with
  | [] -> Ok ()
  | leg :: rest ->
      let* () = play_leg steps ~name leg in
      later rest

let run_slot = 3
let walk_battle_detect_ms = 12_000
let ride_battle_detect_ms = 20_000
let flee_limit_ms = 30_000
let flee_step_wait_ms = 400

let step_toward_run steps slot =
  if slot = run_slot then Input.press steps.submit Wire.A
  else if slot = 0 then Input.press steps.submit Wire.Up
  else Input.press steps.submit Wire.Down

let flee_step steps s =
  match steps.read_battle_slot () with
  | Some slot -> step_toward_run steps slot
  | None ->
      if s.dialog <> No_dialog then Input.press steps.submit Wire.A
      else Input.wait steps.submit flee_step_wait_ms

let rec flee_until_overworld steps ~name ~deadline =
  let s = steps.read_screen () in
  if s.overworld then (
    log steps ~name "fled wild battle; back in the overworld.";
    Ok Map_walk.Fled)
  else if steps.now () >= deadline then
    Error
      (failed ~name "flee_failed"
         "could not flee wild battle back to the overworld within 30 s.")
  else (
    flee_step steps s;
    flee_until_overworld steps ~name ~deadline)

let rec resolve_non_overworld steps ~name ~expect_talk ~deadline =
  let s = steps.read_screen () in
  if s.overworld then Ok Map_walk.Continue
  else if expect_talk && s.dialog <> No_dialog then Ok Map_walk.Talk_started
  else if Option.is_some (steps.read_battle_slot ()) then (
    log steps ~name "wild battle interrupted the walk; fleeing.";
    let deadline = steps.now () +. float_of_int flee_limit_ms in
    flee_until_overworld steps ~name ~deadline)
  else if steps.now () >= deadline && expect_talk then Ok Map_walk.Talk_started
  else if steps.now () >= deadline then
    Error (failed ~name "flee_failed" "no battle menu after ride interrupt.")
  else (
    Input.wait steps.submit flee_step_wait_ms;
    resolve_non_overworld steps ~name ~expect_talk ~deadline)

let check_interrupt steps ~name ~ride ~expect_talk () =
  let s = steps.read_screen () in
  if expect_talk && s.dialog <> No_dialog then Ok Map_walk.Talk_started
  else if s.overworld then Ok Map_walk.Continue
  else
    let ms = if ride then ride_battle_detect_ms else walk_battle_detect_ms in
    resolve_non_overworld steps ~name ~expect_talk
      ~deadline:(steps.now () +. float_of_int ms)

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

let play_sticks steps ~name moves =
  let rec later = function
    | [] -> Ok ()
    | _ :: _ when (steps.read_screen ()).dialog <> No_dialog ->
        log steps ~name "reached the talk; the sticks left are skipped.";
        Ok ()
    | m :: rest ->
        play_stick steps m;
        later rest
  in
  match moves with
  | [] -> Ok ()
  | m :: rest ->
      play_stick steps m;
      later rest

let is_ride : Walk.move_method -> bool = function
  | Ride | Ride_dash -> true
  | Walk | Run | Glide | Fly -> false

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
      let* () =
        Story_walk.race_until_dialog ~stick ~race:(race_story steps)
          (walk_steps steps ~name) mode ~limit_ms:door_limit_ms
      in
      log steps ~name "a dialog box: the talk starts.";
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
