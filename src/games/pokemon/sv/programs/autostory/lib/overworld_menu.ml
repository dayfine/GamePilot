module Input = Story_input

type screen = { overworld : bool; menu_open : bool; map : bool }

type game_steps = {
  read_screen : unit -> screen;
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

let back_to_overworld steps ~gap_ms =
  let rec go pressed =
    match wait_for steps ~timeout_ms:gap_ms (fun s -> s.overworld) with
    | Some _ -> Ok ()
    | None when pressed >= b_presses ->
        Error (steps.failed "overworld_failed" no_overworld_text)
    | None ->
        press steps Wire.B;
        go (pressed + 1)
  in
  go 0

let overworld_wait_ms = 3000
let clear_overworld s = s.overworld && (not s.menu_open) && not s.map

let ensure_overworld steps =
  match wait_for steps ~timeout_ms:overworld_wait_ms clear_overworld with
  | Some _ -> Ok ()
  | None ->
      Error (steps.failed "overworld_failed" "the overworld did not return.")

let menu_wait_ms = 10_000
let menu_retry_ms = 60_000
let menu_look_ms = 3000

(* The fork's loop: X again whenever the overworld shows, until the menu. *)
let rec retry_menu steps ~until =
  if steps.now () > until then
    Error
      (steps.failed "menu_failed" "the main menu did not open within 1 minute.")
  else
    match
      wait_for steps ~timeout_ms:menu_look_ms (fun s ->
          s.menu_open || s.overworld)
    with
    | Some s when s.menu_open -> Ok ()
    | Some _ ->
        steps.log "SV menu: the overworld again: X.";
        press steps Wire.X;
        retry_menu steps ~until
    | None -> retry_menu steps ~until

let open_menu steps =
  press steps Wire.X;
  match wait_for steps ~timeout_ms:menu_wait_ms (fun s -> s.menu_open) with
  | Some _ -> Ok ()
  | None -> retry_menu steps ~until:(steps.now () +. float_of_int menu_retry_ms)

let map_wait_ms = 10_000
let click = { Input.hold = 160; release = 160 }
let unlock_gap_ms = 7000

let open_map steps =
  press steps Wire.Y;
  match wait_for steps ~timeout_ms:map_wait_ms (fun s -> s.map) with
  | Some _ -> Ok ()
  | None -> Error (steps.failed "map_failed" "the map did not open after Y.")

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

let fly_confirm_timing = { Input.hold = 160; release = 1200 }
let fly_zoom_timing = { Input.hold = 160; release = 800 }
let fly_stick_release_ms = 800
let fly_overworld_wait_ms = 30_000

let apply_zoom steps = function
  | Sv_rules.Action.Keep_zoom -> ()
  | Sv_rules.Action.Zoom_in ->
      Input.press_with fly_zoom_timing steps.submit Wire.ZR
  | Sv_rules.Action.Zoom_out ->
      Input.press_with fly_zoom_timing steps.submit Wire.ZL

let fly steps ~zoom ~x ~y ~hold_ms =
  let* () = open_map steps in
  apply_zoom steps zoom;
  if hold_ms > 0 then
    Input.stick_with steps.submit (x, y) ~hold_ms
      ~release_ms:fly_stick_release_ms;
  Input.press_with fly_confirm_timing steps.submit Wire.A;
  Input.press_with fly_confirm_timing steps.submit Wire.A;
  Input.press_with fly_confirm_timing steps.submit Wire.A;
  match
    wait_for steps ~timeout_ms:fly_overworld_wait_ms (fun s -> s.overworld)
  with
  | Some _ -> Ok ()
  | None ->
      Error
        (steps.failed "fly_failed"
           "did not return to the overworld within 30 s of flying.")
