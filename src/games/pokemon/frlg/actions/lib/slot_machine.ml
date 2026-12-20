module M = Menu_input
module Legs = Frlg_overworld.Route_legs

(* Fixed waits, as no reader knows the slot screen: the fade into it, a reel's
   start, between reel stops, and a 1-coin payout counted out 1 a frame-block
   (pret: 8 frames a coin) with the win animation's 120 frames before it. *)
let screen_fade_ms = 3000
let bet_ms = 400
let spin_up_ms = 1200
let reel_stop_ms = 700
let payout_ms = 4000
let quit_box_ms = 1000

let press ~cooldown_ms button =
  Wire.press ~hold_ms:M.button_hold_ms ~cooldown_ms [ button ]

let spin_presses =
  [
    press ~cooldown_ms:bet_ms Wire.Down;
    press ~cooldown_ms:spin_up_ms Wire.A;
    press ~cooldown_ms:reel_stop_ms Wire.A;
    press ~cooldown_ms:reel_stop_ms Wire.A;
    press ~cooldown_ms:payout_ms Wire.A;
  ]

(* Tap_walk's one-tile tap: a turn tap when the player faces another way, the
   D-pad held for a tile, the pause after. *)
let walk_hold_ms = 100
let walk_pause_ms = 260
let to_seat : Grid_geometry.Direction.t list = [ East; South; South ]
let seat_faces : Grid_geometry.Direction.t = West
let to_clerk : Grid_geometry.Direction.t list = [ North; North; West ]
let clerk_faces : Grid_geometry.Direction.t = North

let turn direction =
  ignore (Effects.submit (Legs.turn_tap direction) : Wire.batch_done)

let tap facing direction =
  if facing <> direction then turn direction;
  ignore
    (Effects.submit
       (Legs.mover ~running:false direction walk_hold_ms
       @ [ Wire.Wait { wait_ms = walk_pause_ms } ])
      : Wire.batch_done);
  direction

(* The legs tapped tile by tile from [facing], then a turn to [faces]. *)
let walk ~facing legs ~faces =
  let ended = List.fold_left tap facing legs in
  if ended <> faces then turn faces

let dialog_up () =
  match Effects.read () with
  | Some m -> Frlg_readers.Dialog.dialog_up m
  | None -> false

let wait ms =
  ignore (Effects.submit [ Wire.Wait { wait_ms = ms } ] : Wire.batch_done)

let no_screen _ = false

let play ~log ~spins =
  log (Printf.sprintf "Slots: %d 1-coin spins." spins);
  walk ~facing:clerk_faces to_seat ~faces:seat_faces;
  if dialog_up () then
    M.fail "slots_walk_blocked"
      "a page showed on the way to the slot machine's seat";
  M.press Wire.A;
  M.answer_yes ~code:"slots_no_question" ~taken:no_screen
    "the slot machine's play question";
  wait screen_fade_ms;
  for _ = 1 to spins do
    ignore (Effects.submit spin_presses : Wire.batch_done)
  done;
  M.press ~cooldown_ms:quit_box_ms Wire.B;
  M.press ~cooldown_ms:screen_fade_ms Wire.A;
  M.settle_back ~label:"slots" ~log;
  walk ~facing:seat_faces to_clerk ~faces:clerk_faces
