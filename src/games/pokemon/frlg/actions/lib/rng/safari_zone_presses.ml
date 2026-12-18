(* The save stands one tile south of the gate's middle trigger tile
   (pokefirered FuchsiaCity_SafariZone_Entrance: triggers at (3..5, 3)). The
   dialog is YES to 500 money, then the 30 Safari Balls; the Japanese dialog
   has one line more. The D-pad walks as the fork's tilted stick does, and
   mGBA has it too. *)

(* The fork's enter_safarizone and walk_to_safarizone* presses (see the
   .mli), leg by leg with its holds and gaps in ms. *)

module Route = Frlg_rng.Safari_zone_route

type leg = { button : Wire.button; hold_ms : int; release_ms : int }

(* Walk up onto the trigger, five lines, the Safari Balls' fanfare, two more
   lines (the last one German and Japanese need, pressed for all), and the
   last line before the warp in: 20000 ms. *)
let entrance =
  [
    { button = Wire.Up; hold_ms = 600; release_ms = 400 };
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 3300 };
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 4800 };
  ]

(* From the entrance to the pond in the central area: 5300 ms. *)
let to_pond =
  [
    { button = Wire.Up; hold_ms = 2200; release_ms = 300 };
    { button = Wire.Right; hold_ms = 1600; release_ms = 300 };
    { button = Wire.Up; hold_ms = 600; release_ms = 300 };
  ]

(* Start surfing (A facing the water, YES, its line): 11800 ms from the
   entrance with the walk to the pond. *)
let surf =
  [
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 1300 };
    { button = Wire.A; hold_ms = 200; release_ms = 3300 };
  ]

(* From the entrance to the nearest grass: 2170 ms. *)
let center =
  [
    { button = Wire.Up; hold_ms = 460; release_ms = 300 };
    { button = Wire.Left; hold_ms = 1110; release_ms = 300 };
  ]

(* From the entrance to the east area, then to its nearest grass: 17660 ms. *)
let east =
  [
    { button = Wire.Up; hold_ms = 160; release_ms = 300 };
    { button = Wire.Right; hold_ms = 4400; release_ms = 300 };
    { button = Wire.Up; hold_ms = 3550; release_ms = 300 };
    { button = Wire.Right; hold_ms = 3600; release_ms = 300 };
    { button = Wire.Down; hold_ms = 700; release_ms = 300 };
    { button = Wire.Right; hold_ms = 3450; release_ms = 300 };
  ]

(* From the pond to the grass in the north area: 7110 ms. *)
let north =
  [
    { button = Wire.Up; hold_ms = 2810; release_ms = 300 };
    { button = Wire.Left; hold_ms = 1530; release_ms = 300 };
    { button = Wire.Up; hold_ms = 1870; release_ms = 300 };
  ]

(* Surf past the hedge and leave the pond, walk to the west area and to its
   grass: 20930 ms (the fork's 32930 ms total counts 200 more). *)
let west =
  [
    { button = Wire.Left; hold_ms = 500; release_ms = 300 };
    { button = Wire.Down; hold_ms = 260; release_ms = 500 };
    { button = Wire.Left; hold_ms = 5500; release_ms = 300 };
    { button = Wire.Up; hold_ms = 240; release_ms = 300 };
    { button = Wire.Left; hold_ms = 1200; release_ms = 500 };
    { button = Wire.Left; hold_ms = 2860; release_ms = 300 };
    { button = Wire.Up; hold_ms = 1390; release_ms = 300 };
    { button = Wire.Left; hold_ms = 1510; release_ms = 300 };
    { button = Wire.Down; hold_ms = 770; release_ms = 300 };
    { button = Wire.Left; hold_ms = 2400; release_ms = 300 };
    { button = Wire.Down; hold_ms = 600; release_ms = 300 };
  ]

let walk : Route.area -> leg list = function
  | Center -> center
  | East -> east
  | North -> to_pond @ surf @ north
  | West -> to_pond @ surf @ west

let duration_ms legs =
  List.fold_left (fun sum l -> sum + l.hold_ms + l.release_ms) 0 legs

let command l =
  Wire.press ~hold_ms:l.hold_ms ~cooldown_ms:l.release_ms [ l.button ]

let presses area = List.map command (entrance @ walk area)
