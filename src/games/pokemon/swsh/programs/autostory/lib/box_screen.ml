module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type move = { button : Wire.button; release_ms : int }
type timing = { nav_ms : int; menu_ms : int; pick_ms : int; drop_ms : int }

let ( let* ) = Result.bind
let timing = { nav_ms = 400; menu_ms = 800; pick_ms = 600; drop_ms = 800 }
let party_screen_ms = 1_800
let box_open_ms = 2_500
let box_close_ms = 2_000
let back_timeout_ms = 1_500
let back_tries = 3

(* The X menu's close fades out after it stops reading as open; a walk started
   at once sees the fade as a stall (2026-12-06). *)
let overworld_settle_ms = 1_500
let rows = 5
let columns = 6
let step button release_ms = { button; release_ms }
let navigate n button = List.init n (fun _ -> step button timing.nav_ms)
let pick_up = [ step Wire.A timing.menu_ms; step Wire.A timing.pick_ms ]
let drop = step Wire.A timing.drop_ms

let input (steps : Menu_control.game_steps) :
    Menu_control.screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

(* B closes the box, whose animation swallows a second B pressed too soon;
   then B from the party screen until the X menu shows. *)
let back_to_menu inp =
  Input.press inp Wire.B box_close_ms;
  let at_menu () =
    Input.wait_for inp ~timeout_ms:back_timeout_ms
      (fun (s : Menu_control.screen) -> s.main_menu)
  in
  let rec go tries =
    if tries = 0 then
      Error
        (Failure.cause "box_not_closed"
           "B did not return from the box to the SwSh X menu")
    else (
      Input.press inp Wire.B timing.nav_ms;
      if at_menu () then Ok () else go (tries - 1))
  in
  go back_tries

let run (steps : Menu_control.game_steps) moves ~done_line =
  let inp = input steps in
  let* () = Menu_control.open_menu steps in
  Input.press inp Wire.Right timing.nav_ms;
  Input.press inp Wire.A party_screen_ms;
  Input.press inp Wire.R box_open_ms;
  List.iter (fun m -> Input.press inp m.button m.release_ms) moves;
  let* () = back_to_menu inp in
  Input.press inp Wire.Left timing.nav_ms;
  steps.log done_line;
  let* () = Menu_control.close_menu steps in
  steps.submit [ Wire.Wait { wait_ms = overworld_settle_ms } ];
  Ok ()
