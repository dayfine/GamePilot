module Input = Sv_actions.Story_input
module Icons = Sv_readers.Map_pokecenter_icons

type screen = {
  overworld : bool;
  menu_open : bool;
  map : Sv_readers.Map_screen.t;
  map_region : Sv_readers.Map_region.t option;
  place_menu : Sv_readers.Map_place_menu.t;
  dialog : Sv_readers.Dialog_box.t;
}

type game_steps = {
  read_screen : unit -> screen;
  read_pokecenter_icons : unit -> Icons.icon list option;
  read_fast_travel_icons : unit -> Icons.icon list option;
  read_map_window : unit -> Sv_readers.Gray_pgm.t option;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind
let press steps = Input.press steps.submit

let wait_for steps ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms check

let b_presses = 10

let no_overworld_text =
  Printf.sprintf "no overworld after %d presses of B." b_presses

let back_to_overworld ?(battle_shown = fun () -> false) steps ~gap_ms =
  (* The menu fades over the overworld: B is done only once it is gone, or
     a press right after (Plus) lands on the menu. *)
  let back s = (s.overworld && not s.menu_open) || battle_shown () in
  let rec go pressed =
    match wait_for steps ~timeout_ms:gap_ms back with
    | Some _ -> Ok ()
    | None when pressed >= b_presses ->
        Error (steps.failed "overworld_failed" no_overworld_text)
    | None ->
        press steps Wire.B;
        go (pressed + 1)
  in
  go 0

let overworld_wait_ms = 3000
let clear_overworld s = s.overworld && (not s.menu_open) && s.map = Not_shown

let ensure_overworld steps =
  match wait_for steps ~timeout_ms:overworld_wait_ms clear_overworld with
  | Some _ -> Ok ()
  | None ->
      Error (steps.failed "overworld_failed" "the overworld did not return.")

let menu_wait_ms = 10_000
let menu_retry_ms = 60_000
let menu_look_ms = 3000

type opened = Menu_opened | Dialog_shown | Battle_shown

(* What a wait for the menu stops on: the menu, a dialog box when [on_dialog],
   or a wild battle [battle_shown] reads off the overworld. *)
let opened_by ~on_dialog ~battle_shown s =
  if s.menu_open then Some Menu_opened
  else if on_dialog && s.dialog <> No_dialog then Some Dialog_shown
  else if (not s.overworld) && battle_shown () then Some Battle_shown
  else None

let read_opened steps ~on_dialog ~battle_shown () =
  let s = steps.read_screen () in
  (s, opened_by ~on_dialog ~battle_shown s)

let wait_opened steps ~on_dialog ~battle_shown ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now
    ~read:(read_opened steps ~on_dialog ~battle_shown)
    ~timeout_ms check

(* The fork's loop: X again whenever the overworld shows, until the menu. *)
let rec retry_menu steps ~on_dialog ~battle_shown ~until =
  let seen (s, opened) = Option.is_some opened || s.overworld in
  if steps.now () > until then
    Error
      (steps.failed "menu_failed" "the main menu did not open within 1 minute.")
  else
    match
      wait_opened steps ~on_dialog ~battle_shown ~timeout_ms:menu_look_ms seen
    with
    | Some (_, Some opened) -> Ok opened
    | Some (_, None) ->
        steps.log "SV menu: the overworld again: X.";
        press steps Wire.X;
        retry_menu steps ~on_dialog ~battle_shown ~until
    | None -> retry_menu steps ~on_dialog ~battle_shown ~until

let open_menu_watching steps ~on_dialog ~battle_shown =
  press steps Wire.X;
  let shown (_, opened) = Option.is_some opened in
  match
    wait_opened steps ~on_dialog ~battle_shown ~timeout_ms:menu_wait_ms shown
  with
  | Some (_, Some opened) -> Ok opened
  | Some (_, None) | None ->
      retry_menu steps ~on_dialog ~battle_shown
        ~until:(steps.now () +. float_of_int menu_retry_ms)

let open_menu steps =
  Result.map ignore
    (open_menu_watching steps ~on_dialog:false ~battle_shown:(fun () -> false))

let open_menu_unless_interrupted steps ~battle_shown =
  open_menu_watching steps ~on_dialog:true ~battle_shown

let map_wait_ms = 10_000
let click = { Input.hold = 160; release = 160 }
let unlock_gap_ms = 7000

(* Right after a save loads, the first Y can be dropped: Y once more if the map
   has not shown after half the wait, from the overworld alone (Y on a wild
   battle's menu opens a status view). *)
let map_shown steps =
  Option.is_some
    (wait_for steps ~timeout_ms:(map_wait_ms / 2) (fun s -> s.map <> Not_shown))

let open_map_again steps =
  (steps.read_screen ()).overworld
  &&
  (press steps Wire.Y;
   map_shown steps)

let open_map steps =
  press steps Wire.Y;
  if map_shown steps || open_map_again steps then Ok ()
  else Error (steps.failed "map_failed" "the map did not open after Y.")

let unlock_minimap steps =
  let* () = open_map steps in
  Input.press_with click steps.submit Wire.RStick;
  Input.press_with click steps.submit Wire.RStick;
  Input.press_with { hold = 160; release = 800 } steps.submit Wire.B;
  back_to_overworld steps ~gap_ms:unlock_gap_ms

type press = { button : Wire.button; timing : Input.press_timing }

let dpad = { Input.hold = 120; release = 320 }
let quick = { Input.hold = 160; release = 320 }

let swap_presses =
  [
    { button = Wire.A; timing = { hold = 160; release = 5000 } };
    { button = Wire.Right; timing = { hold = 120; release = 1000 } };
    { button = Wire.Y; timing = quick };
    { button = Wire.A; timing = quick };
    { button = Wire.Down; timing = dpad };
    { button = Wire.Down; timing = dpad };
    { button = Wire.Down; timing = dpad };
    { button = Wire.Down; timing = dpad };
    { button = Wire.A; timing = quick };
  ]

let party_column = { Input.hold = 120; release = 1000 }
let b_gap_ms = 3000

let swap_moves steps =
  steps.log "swapping the starter's moves 1 and 3.";
  let* () = back_to_overworld steps ~gap_ms:b_gap_ms in
  let* () = open_menu steps in
  Input.press_with party_column steps.submit Wire.Left;
  press steps Wire.A;
  List.iter
    (fun p -> Input.press_with p.timing steps.submit p.button)
    swap_presses;
  back_to_overworld steps ~gap_ms:b_gap_ms

let fly_zoom_timing = { Input.hold = 160; release = 800 }

let apply_zoom steps = function
  | Sv_rules.Action.Keep_zoom -> ()
  | Sv_rules.Action.Zoom_in ->
      Input.press_with fly_zoom_timing steps.submit Wire.ZR
  | Sv_rules.Action.Zoom_out ->
      Input.press_with fly_zoom_timing steps.submit Wire.ZL

let fly_switch_timing = { Input.hold = 160; release = 2000 }
let tutorial_watch_ms = 2500
let tutorial_pages = 4

(* The first map opened with two regions unlocked shows a "Switching between
   Maps" page about 2 s after the map; a press then is dropped. Watching for
   it also lets the map settle. *)
let tutorial_shows steps =
  Option.is_some
    (wait_for steps ~timeout_ms:tutorial_watch_ms (fun s -> s.map = Tutorial))

let clear_map_tutorial steps =
  let rec go turned =
    if not (tutorial_shows steps) then Ok ()
    else if turned >= tutorial_pages then
      Error
        (steps.failed "map_failed"
           "the map's tutorial still shows after 4 presses of A.")
    else (
      steps.log "SV map: the tutorial's page: A.";
      press steps Wire.A;
      go (turned + 1))
  in
  go 0

let region_read : Sv_rules.Fly_route.region -> Sv_readers.Map_region.t =
  function
  | Paldea -> Paldea
  | Kitakami -> Kitakami
  | Blueberry -> Blueberry

let region_presses = 2
let region_look_ms = 2000

(* R cycles Blueberry, Paldea, Kitakami: twice reaches any region. *)
let region_shows steps want =
  Option.is_some
    (wait_for steps ~timeout_ms:region_look_ms (fun s -> s.map_region = want))

let region_failed steps name =
  Error
    (steps.failed "map_failed"
       (Printf.sprintf "%s's map did not show after %d presses of R." name
          region_presses))

let switch_region steps region =
  let want = Some (region_read region) in
  let name = Sv_rules.Fly_route.region_name region in
  let rec go pressed =
    Input.press_with fly_switch_timing steps.submit Wire.R;
    if region_shows steps want then
      Ok (steps.log ("SV fly: on " ^ name ^ "'s map."))
    else if pressed + 1 < region_presses then go (pressed + 1)
    else region_failed steps name
  in
  go 0

let switch_map steps = function
  | None -> Ok ()
  | Some region -> switch_region steps region

let press_stick steps ({ stick; hold_ms } : Sv_rules.Fly_route.pulse)
    ~release_ms =
  Input.stick_with steps.submit stick ~hold_ms ~release_ms

let pan_steps steps : Map_pan.game_steps =
  let { read_map_window = read_window; log; _ } = steps in
  { read_window; press = press_stick steps; log }

let snap_to_flypoint steps flypoint ~move_px =
  let { read_pokecenter_icons; read_fast_travel_icons; log; _ } = steps in
  let move = Map_pan.press_route (pan_steps steps)
  and zoom = apply_zoom steps in
  match
    Pokecenter_snap.run ~flypoint ~move_px
      { read_pokecenter_icons; read_fast_travel_icons; move; zoom; log }
  with
  | Done -> Ok ()
  | Map_closed ->
      Error (steps.failed "map_failed" "the map closed before the snap.")

let fly_steps ?(flypoint = Sv_rules.Fly_route.Pokecenter) ?(move_px = 0.) steps
    : Fly_from_map.game_steps =
  let read_screen () : Fly_from_map.screen =
    let { overworld; map; place_menu; _ } = steps.read_screen () in
    { overworld; map; place_menu }
  in
  let snap_to_flypoint () = snap_to_flypoint steps flypoint ~move_px in
  let { submit; now; failed; log; _ } = steps in
  { read_screen; snap_to_flypoint; submit; now; failed; log }

let fly_here steps = Fly_from_map.fly (fly_steps steps) ~snap_again:false

let fly steps ~zoom ~(route : Sv_rules.Fly_route.t) =
  let* () = open_map steps in
  let* () = clear_map_tutorial steps in
  let* () = switch_map steps route.switch_to in
  apply_zoom steps zoom;
  Map_pan.move (pan_steps steps) route;
  let move_px = Float.hypot route.east_px route.north_px in
  let fly_steps = fly_steps ~flypoint:route.snap_to ~move_px steps in
  let* () = fly_steps.snap_to_flypoint () in
  Fly_from_map.fly fly_steps ~snap_again:true

(* The fork's ZL before its fly to the flypoint the player stands on. *)
let overlap_zoom_out = { Input.hold = 320; release = 800 }

let fly_to_overlapping_flypoint steps =
  let* () = open_map steps in
  let* () = clear_map_tutorial steps in
  Input.press_with overlap_zoom_out steps.submit Wire.ZL;
  fly_here steps
