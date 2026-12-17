(* Sv_readers.Far_band on console runs' wild battles in Area Zero (Scarlet,
   console A, 2026-12-15 and 16): fixtures/far_band/bands.pgm stacks 36 bands
   top to bottom, each the 640x360 frame's top 160 rows shrunk to 160x40 in
   gray (OpenCV BGR2GRAY, INTER_AREA), as the daemon's probe gives them. Three
   a battle: the last walking frame with the minimap before the battle's
   intro, the battle menu's first frame, and the first overworld frame after
   the flee. By battle:

   0 99.48 testing 1 frames 525 566 604, 1 99.48 testing 2 478 518 565,
   2 99.48 testing 3 314 361 410, 3 99.47 testing 5 344 391 440,
   4 99.31 testing 1 305 353 401, 5 99.32 testing 1 436 485 533,
   6 99.32 testing 2 297 343 390, 7 99.32 testing 5 375 420 470,
   8 99.33 testing 1 426 474 523; and with no far scene before the battle (a
   rock face up close): 9 99.30 testing 1 528 565 614, 10 99.32 testing 2
   485 555 559, 11 99.32 testing 7 515 563 611.

   By eye, battles 0-8 open with the camera where the walk left it, and every
   flee leaves it where the battle had it. *)

open OUnit2
open Matchers
open Sv_readers

let read_file path = In_channel.with_open_bin path In_channel.input_all

let sheet =
  lazy
    (match Gray_pgm.decode (read_file "fixtures/far_band/bands.pgm") with
    | Ok p -> p
    | Error e -> failwith ("bands.pgm: " ^ e))

let band k =
  let size = Far_band.width * Far_band.height in
  let pixels = String.sub (Lazy.force sheet).pixels (k * size) size in
  { Gray_pgm.width = Far_band.width; height = Far_band.height; pixels }

let pre b = band (3 * b)
let menu b = band ((3 * b) + 1)
let post b = band ((3 * b) + 2)
let readable = List.init 9 Fun.id
let rock_faces = [ 9; 10; 11 ]

let yaw_within ~msg deg =
  is_some_and
    (matching ~msg
       (fun (r : Far_band.reading) -> Some (Float.abs r.yaw_deg))
       (lt (module Float_ord) deg))

let test_menu_keeps_walking_yaw _ =
  List.iter
    (fun b ->
      assert_that
        (Far_band.measure ~reference:(pre b) ~current:(menu b))
        (yaw_within
           ~msg:(Printf.sprintf "battle %d: menu against the walk" b)
           4.))
    readable

let test_flee_keeps_battle_yaw _ =
  List.iter
    (fun b ->
      assert_that
        (Far_band.measure ~reference:(menu b) ~current:(post b))
        (yaw_within
           ~msg:(Printf.sprintf "battle %d: after the flee against the menu" b)
           2.))
    readable

let test_rock_face_unread _ =
  List.iter
    (fun b ->
      assert_that
        (Far_band.measure ~reference:(pre b) ~current:(menu b))
        (matching
           ~msg:(Printf.sprintf "battle %d: no far scene" b)
           Option.some is_none))
    rock_faces

(* The band moved [dx] pixels right, the edge repeated: the camera turned
   left. *)
let moved (p : Gray_pgm.t) dx =
  let pixels =
    String.init (String.length p.pixels) (fun i ->
        let x = i mod p.width and y = i / p.width in
        let src = max 0 (min (p.width - 1) (x - dx)) in
        p.pixels.[(y * p.width) + src])
  in
  { p with pixels }

let test_shift_is_yaw _ =
  let reference = pre 0 in
  let yaw dx =
    Option.map
      (fun (r : Far_band.reading) -> r.yaw_deg)
      (Far_band.measure ~reference ~current:(moved reference dx))
  in
  (* 10 band px are 120 game px: atan (120 / 1260) is 5.4 degrees. *)
  assert_that (yaw 10) (is_some_and (float_equal ~epsilon:0.3 (-5.4)));
  assert_that (yaw (-20)) (is_some_and (float_equal ~epsilon:0.3 10.8));
  assert_that (yaw 0) (is_some_and (float_equal ~epsilon:0.1 0.))

let test_wrong_size _ =
  let small = { Gray_pgm.width = 2; height = 2; pixels = "abcd" } in
  assert_that (Far_band.locate ~reference:small ~current:(pre 0)) is_none

let () =
  run_test_tt_main
    ("far_band"
    >::: [
           "menu keeps the walking yaw" >:: test_menu_keeps_walking_yaw;
           "flee keeps the battle yaw" >:: test_flee_keeps_battle_yaw;
           "rock face unread" >:: test_rock_face_unread;
           "shift is yaw" >:: test_shift_is_yaw;
           "wrong size" >:: test_wrong_size;
         ])
