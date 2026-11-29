(* The run-time eye template cut (#423) on real 1080p frames of console A's
   player: the Ramanas Park Soul room at the pedestal and inside the Mystery
   Space (eye_frames/, gray crops of 100x98 around the capture box). No full
   resolution frame of a closed eye was ever saved, so the blinks are drawn on:
   the eye opening, from the upper lid's line to the lower lid, filled with the
   skin below it and a dark lid line across, as the game draws a shut eye. The player sways a few pixels as the capture runs.

   The cut must land on the eye the hand-cut crops of 2026-11-29 cover
   (player_eye_soul_room.png 18x20 at (965, 752); chamber_eye_soul_room.png
   18x30 at (966, 588) of the 1920x1080 frame), score 0.9 or more on the other
   real frames of that room and dip on the drawn blinks; and frames without
   blinks, or with blinks off the 1.017 s tick, are refused. *)

open OUnit2
open Matchers
open Bdsp_readers
module EBF = Eye_blink_frames
module ECM = Eye_change_maps
module Cut = Eye_template_cut

type room = {
  files : string list;  (** eye_frames/<file>.pgm, the first one swayed *)
  origin : int * int;  (** the crops' top-left corner in the 1080p frame *)
  eye : int * int * int * int;  (** the eye opening, x0, y0, x1, y1 *)
  lid : int;  (** the shut lid's row *)
  pupil : int * int * int * int;  (** the open eye's darkest pixels *)
  hand_centre : float * float;  (** the hand-cut crop's centre *)
}

let pedestal =
  {
    files = [ "pedestal_s1"; "pedestal_s2"; "pedestal_s5"; "pedestal_s8" ];
    origin = (925, 701);
    eye = (969, 755, 981, 775);
    lid = 767;
    pupil = (975, 762, 978, 767);
    hand_centre = (965. +. 9., 752. +. 10.);
  }

let chamber =
  {
    files = [ "chamber_c01"; "chamber_c07"; "chamber_c14"; "chamber_c21" ];
    origin = (925, 558);
    eye = (969, 596, 980, 614);
    lid = 607;
    pupil = (974, 600, 976, 608);
    hand_centre = (966. +. 9., 588. +. 15.);
  }

let read_pgm name : Gray_image.t =
  let text =
    In_channel.with_open_bin
      (Filename.concat "eye_frames" (name ^ ".pgm"))
      In_channel.input_all
  in
  Scanf.sscanf text "P5\n%d %d\n255\n%n" (fun width height start ->
      {
        Gray_image.width;
        height;
        pixels = String.sub text start (width * height);
      })

(* The capture box inside a crop, and how far the player sways. *)
let region_w = 88
let region_h = 86
let pad = 6
let frame_ms = 1000. /. 30.

let sway i =
  let phase = 2. *. Float.pi *. float_of_int i /. 60. in
  ( int_of_float (Float.round (cos phase)),
    int_of_float (Float.round (2. *. sin phase)) )

let shut room (image : Gray_image.t) ~dx ~dy =
  let ox, oy = room.origin in
  let x0, y0, x1, y1 = room.eye in
  let b = Bytes.of_string image.pixels in
  let set x y v = Bytes.set b ((y * image.width) + x) (Char.chr v) in
  for x = x0 to x1 do
    let skin =
      Gray_image.get image (x - ox - pad + dx) (y1 - oy - pad + dy + 3)
    in
    for y = y0 to y1 do
      set (x - ox - pad + dx) (y - oy - pad + dy) skin
    done;
    if x > x0 && x < x1 then (
      set (x - ox - pad + dx) (room.lid - oy - pad + dy) 70;
      set (x - ox - pad + dx) (room.lid - oy - pad + dy + 1) 70)
  done;
  { image with pixels = Bytes.to_string b }

(* [n] frames at 30 fps of the room's first crop, swayed, each blink shut for
   four frames from its start. *)
let frames ?(n = 180) room ~blinks =
  let source = read_pgm (List.hd room.files) in
  Array.init n (fun i ->
      let dx, dy = sway i in
      let image =
        Option.get
          (Gray_image.crop source ~x:(pad - dx) ~y:(pad - dy) ~w:region_w
             ~h:region_h)
      in
      let closed = List.exists (fun b -> i >= b && i < b + 4) blinks in
      let image = if closed then shut room image ~dx ~dy else image in
      { ECM.t_ms = float_of_int i *. frame_ms; image })
  |> ECM.of_frames

(* Three ticks (3.05 s, 92 frames) apart. *)
let on_tick = [ 45; 137 ]

let cut_ok room =
  match Cut.cut (frames room ~blinks:on_tick) with
  | Ok c -> c
  | Error e -> assert_failure ("cut refused: " ^ e)

(* Where the template sits on the unswayed crop, in the 1080p frame. *)
let placed room (c : Cut.cut) =
  let source = read_pgm (List.hd room.files) in
  let p =
    Option.get
      (Gray_image.best_ncc source ~template:c.template ~x:0 ~y:0 ~reach:100)
  in
  let ox, oy = room.origin in
  (ox + p.x, oy + p.y)

let check_room room _ =
  let c = cut_ok room in
  let x, y = placed room c in
  let half n = float_of_int n /. 2. in
  let cx = float_of_int x +. half c.template.width
  and cy = float_of_int y +. half c.template.height in
  let hx, hy = room.hand_centre in
  let px0, py0, px1, py1 = room.pupil in
  assert_that
    (x <= px0 && y <= py0
    && x + c.template.width > px1
    && y + c.template.height > py1)
    (equal_to ~msg:"the cut covers the pupil" true);
  assert_that
    (Float.abs (cx -. hx), Float.abs (cy -. hy))
    (pair (le (module Float_ord) 3.) (le (module Float_ord) 5.));
  assert_that c.open_score (ge (module Float_ord) Cut.min_open_score);
  assert_that c.closed_score (lt (module Float_ord) 0.8);
  (* The other real frames of the room: other moments, other sways. *)
  List.iter
    (fun name ->
      let image = read_pgm name in
      let p =
        Option.get
          (Gray_image.best_ncc image ~template:c.template ~x:0 ~y:0 ~reach:100)
      in
      assert_that (name, p.score) (field snd (ge (module Float_ord) 0.9)))
    (List.tl room.files)

let refused ~blinks room =
  match Cut.cut (frames room ~blinks) with Ok _ -> None | Error e -> Some e

let test_no_blink _ =
  assert_that
    (refused ~blinks:[] pedestal)
    (is_some_and (contains_substring "saw 0 blink"))

let test_off_tick _ =
  (* 2.5 s apart: 2.46 ticks. *)
  assert_that
    (refused ~blinks:[ 45; 120 ] pedestal)
    (is_some_and (contains_substring "not whole"))

let test_double_blink _ =
  (* A double blink (0.4 s) is one roll; the next roll comes 4 ticks later. *)
  let found = EBF.find (frames pedestal ~blinks:[ 30; 42; 30 + 122 ]) in
  assert_that (List.length found.runs) (equal_to 3);
  assert_that (List.length found.rolls) (equal_to 2);
  assert_that (EBF.check_rolls found) is_ok

(* Console A's pedestal capture of 2026-11-29 (run static-rng-testing-8), whose
   blinks the cut first missed: the frames the daemon sent from 55.0 to 56.2 s
   and 66.3 to 68.0 s of its clock, cropped to 72x60 at (0, 24) of the 89x87
   capture (eye_frames/pedestal_capture.pgm, stacked, and .times; made by
   dev/reader_fixtures/eye_capture_clip.py). The player sways about 5 pixels
   in a 2.8 s circle; the capture holds both his eyes, the left one cut off at
   its edge. The hand-cut crop (player_eye_soul_room.png) matches the first
   frame best at (33, 20), its pupil at (43..46, 30..35); it dips below 0.6 on
   the blinks from 55.51, 55.88 (a double blink: one roll), 66.65 and 67.66 s,
   the lid already half shut a frame before each. *)
let console_frame_h = 60
let console_hand = (33, 20, 18, 20)
let console_pupil = (43, 30, 46, 35)
let console_rolls = [ 55.48; 66.62; 67.63 ]

let console_frames () =
  let stack = read_pgm "pedestal_capture" in
  let times =
    In_channel.with_open_text
      (Filename.concat "eye_frames" "pedestal_capture.times")
      In_channel.input_lines
    |> List.map float_of_string
  in
  let size = stack.width * console_frame_h in
  List.mapi
    (fun k t_ms ->
      {
        ECM.t_ms;
        image =
          {
            Gray_image.width = stack.width;
            height = console_frame_h;
            pixels = String.sub stack.pixels (k * size) size;
          };
      })
    times
  |> Array.of_list

let roll_tolerance_s = 0.05

let test_console_blinks _ =
  let found = EBF.find (ECM.of_frames (console_frames ())) in
  assert_that found.rolls
    (elements_are
       (List.map (float_equal ~epsilon:roll_tolerance_s) console_rolls));
  assert_that (EBF.check_rolls found) is_ok

let overlap (ax, ay, aw, ah) (bx, by, bw, bh) =
  let span a0 al b0 bl = max 0 (min (a0 + al) (b0 + bl) - max a0 b0) in
  span ax aw bx bw * span ay ah by bh

let test_console_cut _ =
  let frames = console_frames () in
  match Cut.cut (ECM.of_frames frames) with
  | Error e -> assert_failure ("cut refused: " ^ e)
  | Ok c ->
      let w = c.template.width and h = c.template.height in
      let p =
        Option.get
          (Gray_image.best_ncc frames.(0).image ~template:c.template ~x:0 ~y:0
             ~reach:100)
      in
      let px0, py0, px1, py1 = console_pupil in
      assert_that
        (p.x <= px0 && p.y <= py0 && p.x + w > px1 && p.y + h > py1)
        (equal_to ~msg:"the cut covers the pupil" true);
      let _, _, hw, hh = console_hand in
      assert_that
        (2 * overlap (p.x, p.y, w, h) console_hand)
        (ge (module Int_ord) (hw * hh));
      assert_that c.open_score (ge (module Float_ord) Cut.min_open_score);
      assert_that c.closed_score (lt (module Float_ord) 0.5)

(* The second clip half a tick later: the same blinks, off the tick. *)
let test_console_off_tick _ =
  let late = 66_000. and shift_ms = 500. in
  let frames =
    Array.map
      (fun (f : ECM.frame) ->
        if f.t_ms > late then { f with t_ms = f.t_ms +. shift_ms } else f)
      (console_frames ())
  in
  assert_that
    (Result.map ignore (Cut.cut (ECM.of_frames frames)))
    (is_error_and_holds (contains_substring "not whole"))

let () =
  run_test_tt_main
    ("eye_template_cut"
    >::: [
           "pedestal (Soul room)" >:: check_room pedestal;
           "chamber (Soul room)" >:: check_room chamber;
           "no blink" >:: test_no_blink;
           "blinks off the tick" >:: test_off_tick;
           "double blink" >:: test_double_blink;
           "console capture: blinks" >:: test_console_blinks;
           "console capture: cut" >:: test_console_cut;
           "console capture: off the tick" >:: test_console_off_tick;
         ])
