module Input = Story_input

type screen = {
  overworld : bool;
  dialog : Sv_readers.Dialog_box.t;
  yes_no : Sv_readers.Yes_no.t;
  white_a : bool;
  map : Sv_readers.Map_screen.t;
}

type game_steps = {
  read_screen : unit -> screen;
  submit : Input.submit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind
let press steps = Input.press steps.submit
let wait steps = Input.wait steps.submit

let wait_for steps ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms check

(* The map opened from the overworld, its tutorial cleared. *)
let map_wait_ms = 10_000
let map_limit_ms = 120_000

(* A map read counts once it holds [map_settle_ms]: the map's opening
   animation shows the exit before the rotate hint, and the tutorial comes up
   about 1 s after the map. *)
let map_settle_ms = 2000

let held steps (s : screen) =
  wait steps map_settle_ms;
  let later = steps.read_screen () in
  if later.map = s.map then Some later else None

let settled_read steps =
  let s = steps.read_screen () in
  if s.map = Not_shown then Some s else held steps s

let rec fix_map steps ~deadline =
  if steps.now () >= deadline then
    Error
      (steps.failed "map_failed"
         "the map's fixed view did not show within 2 min.")
  else
    let again () = fix_map steps ~deadline in
    match settled_read steps with
    | None -> again ()
    | Some s -> fix_map_on steps s again

and fix_map_on steps s again =
  match s.map with
  | Fixed ->
      steps.log "map in fixed view.";
      Ok ()
  | Tutorial ->
      press steps Wire.A;
      again ()
  | Rotating ->
      steps.log "map in rotating view: right stick click.";
      press steps Wire.RStick;
      again ()
  | Not_shown when s.overworld ->
      press steps Wire.Y;
      again ()
  | Not_shown when s.dialog = Finished ->
      press steps Wire.B;
      again ()
  | Not_shown when s.white_a || s.yes_no <> Not_shown ->
      press steps Wire.A;
      again ()
  | Not_shown ->
      wait steps Input.poll_ms;
      again ()

let open_map steps =
  if
    Option.is_none
      (wait_for steps ~timeout_ms:map_wait_ms (fun s -> s.overworld))
  then
    Error
      (steps.failed "map_failed"
         "no overworld within 10 s to open the map from.")
  else (
    steps.log "opening the map: Y.";
    press steps Wire.Y;
    let deadline = steps.now () +. float_of_int map_limit_ms in
    fix_map steps ~deadline)

(* Leaving the phone: Y every 8 s, at most 10, until the overworld. *)
let leave_wait_ms = 8000
let leave_presses = 10

let rec leave_until_overworld steps pressed =
  if pressed >= leave_presses then
    Error (steps.failed "map_failed" "no overworld after 10 presses of Y.")
  else (
    press steps Wire.Y;
    match wait_for steps ~timeout_ms:leave_wait_ms (fun s -> s.overworld) with
    | Some _ -> Ok ()
    | None -> leave_until_overworld steps (pressed + 1))

let leave_phone steps = leave_until_overworld steps 0

type marker = { cursor : float * float; cursor_ms : int }

(* The fork's release after the cursor's tilt. *)
let cursor_release_ms = 1000

let set_marker steps m =
  steps.log "setting a new map marker.";
  let* () = open_map steps in
  press steps Wire.ZR;
  Input.stick_with steps.submit m.cursor ~hold_ms:m.cursor_ms
    ~release_ms:cursor_release_ms;
  press steps Wire.A;
  press steps Wire.A;
  leave_phone steps
