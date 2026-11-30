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
   blinks, or with blinks off the 1.017 s tick, are refused.

   The same cuts in the one large capture box of every room (Eye_blink_sites,
   at the end): the console capture's real blinks and the chamber's drawn ones
   pasted over stills of the rooms, with a flicker beside the eye or alone. No
   capture of the large box has been recorded yet; the next console run's wire
   log holds one. *)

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
let region_frames ?(n = 180) room ~blinks =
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

let frames ?n room ~blinks = ECM.of_frames (region_frames ?n room ~blinks)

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

(* A stacked capture of [eye_frames/<name>.pgm] and its [.times], each frame
   [frame_h] tall. *)
let stacked_frames name ~frame_h =
  let stack = read_pgm name in
  let times =
    In_channel.with_open_text
      (Filename.concat "eye_frames" (name ^ ".times"))
      In_channel.input_lines
    |> List.map float_of_string
  in
  let size = stack.width * frame_h in
  List.mapi
    (fun k t_ms ->
      {
        ECM.t_ms;
        image =
          {
            Gray_image.width = stack.width;
            height = frame_h;
            pixels = String.sub stack.pixels (k * size) size;
          };
      })
    times
  |> Array.of_list

let console_frames () =
  stacked_frames "pedestal_capture" ~frame_h:console_frame_h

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

(* The one large capture box of every room (Eye_template_capture.capture_box):
   1920x1080 pixels 864..1055 by 540..820. Its surroundings come from console
   A's stills of 2026-11-29 (eye_frames/*_surroundings.pgm, made by
   dev/reader_fixtures/eye_surroundings.py from the frames the crops above were
   cut from); what moves near the eye is pasted over them at its place. *)
let box_x = 864
let box_y = 540

let paste (onto : Gray_image.t) ~x ~y (image : Gray_image.t) =
  let b = Bytes.of_string onto.pixels in
  for r = 0 to image.height - 1 do
    Bytes.blit_string image.pixels (r * image.width) b
      (((y + r) * onto.width) + x)
      image.width
  done;
  { onto with pixels = Bytes.to_string b }

(* Where the template sits on a frame, its corner in the 1080p frame. *)
let placed_on (image : Gray_image.t) (c : Cut.cut) =
  let p =
    Option.get
      (Gray_image.best_ncc image ~template:c.template ~x:0 ~y:0
         ~reach:(max image.width image.height))
  in
  (box_x + p.x, box_y + p.y)

let covers (c : Cut.cut) (x, y) (px0, py0, px1, py1) =
  x <= px0 && y <= py0
  && x + c.template.width > px1
  && y + c.template.height > py1

(* The console capture of the pedestal (above) as the large box saw it: its
   clips pasted at their place, (931, 731), over the room's still, whose gray
   levels eye_surroundings.py matched to the capture's. The clips are real
   frames of both eyes blinking; the still around them does not move. The
   capture's left edge cuts the left eye's outer corner. *)
let console_at = (931, 731)

(* The pupils in the 1080p frame: the left eye's, and the right one's. *)
let console_pupils =
  let cx, cy = console_at in
  let px0, py0, px1, py1 = console_pupil in
  [
    (cx + 4, cy + 30, cx + 8, cy + 35); (cx + px0, cy + py0, cx + px1, cy + py1);
  ]

let in_the_box ?(also = fun _ image -> image) () =
  let surroundings = read_pgm "pedestal_surroundings" in
  let cx, cy = console_at in
  Array.map
    (fun (f : ECM.frame) ->
      {
        f with
        image =
          also f.t_ms
            (paste surroundings ~x:(cx - box_x) ~y:(cy - box_y) f.image);
      })
    (console_frames ())

let check_on_an_eye frames =
  match Eye_blink_sites.cut (ECM.of_frames frames) with
  | Error e -> assert_failure ("cut refused: " ^ e)
  | Ok c ->
      let at = placed_on frames.(0).image c in
      assert_that
        (List.exists (covers c at) console_pupils)
        (equal_to ~msg:"the cut covers a pupil" true);
      assert_that c.open_score (ge (module Float_ord) Cut.min_open_score);
      assert_that c.closed_score (lt (module Float_ord) 0.7);
      assert_that c.rolls
        (elements_are
           (List.map (float_equal ~epsilon:roll_tolerance_s) console_rolls))

let test_console_in_the_box _ = check_on_an_eye (in_the_box ())

(* Something else in the box blinks too, off the tick: a 12-pixel square on
   the slate above the player lights up for a tenth of a second every 0.7 s.
   It is a site of its own, refused; the eye's site is cut. *)
let flicker_ms = 700.
let flicker_on_ms = 100.
let flicker_side = 12
let flicker_at = (90, 40)

let flicker t_ms (image : Gray_image.t) =
  if Float.rem t_ms flicker_ms >= flicker_on_ms then image
  else
    let x, y = flicker_at in
    paste image ~x ~y
      {
        Gray_image.width = flicker_side;
        height = flicker_side;
        pixels = String.make (flicker_side * flicker_side) '\240';
      }

let test_console_with_flicker _ =
  let frames = in_the_box ~also:flicker () in
  let sites = Eye_blink_sites.find (ECM.of_frames frames) in
  let fx, fy = flicker_at in
  assert_that
    (List.exists
       (fun (s : Eye_blink_sites.site) ->
         s.x <= fx && s.y <= fy
         && s.x + s.w >= fx + flicker_side
         && s.y + s.h >= fy + flicker_side)
       sites)
    (equal_to ~msg:"the flicker is a site" true);
  check_on_an_eye frames

(* The flicker alone, the eyes still: refused, no window of it scoring as an
   eye. *)
let test_flicker_alone _ =
  let surroundings = read_pgm "pedestal_surroundings" in
  let frames =
    Array.map
      (fun (f : ECM.frame) -> { f with image = flicker f.t_ms surroundings })
      (console_frames ())
  in
  assert_that
    (Result.map ignore (Eye_blink_sites.cut (ECM.of_frames frames)))
    (is_error_and_holds (contains_substring "no eye window"))

(* The Soul room's chamber as the large box sees it: four stills of the room
   (moving cloud shadows on the grass) faded one into the next, the swayed
   crop of the player's face with its drawn blinks pasted at its place. Only
   the right eye is drawn shut, so the cut must land on it. *)
let chamber_stills = [ "c01"; "c10"; "c20"; "c30" ]

let blend (a : Gray_image.t) (b : Gray_image.t) w =
  {
    a with
    pixels =
      String.init (String.length a.pixels) (fun p ->
          let v k (i : Gray_image.t) = float_of_int (Char.code i.pixels.[k]) in
          Char.chr
            (int_of_float (Float.round (((1. -. w) *. v p a) +. (w *. v p b)))));
  }

let chamber_in_the_box () =
  let stills =
    Array.of_list
      (List.map
         (fun s -> read_pgm ("chamber_surroundings_" ^ s))
         chamber_stills)
  in
  let region = region_frames chamber ~blinks:on_tick in
  let n = Array.length region in
  let fades = Array.length stills - 1 in
  let ox, oy = chamber.origin in
  Array.mapi
    (fun i (f : ECM.frame) ->
      let pos = float_of_int (i * fades) /. float_of_int n in
      let k = int_of_float pos in
      let still = blend stills.(k) stills.(k + 1) (pos -. float_of_int k) in
      {
        f with
        image = paste still ~x:(ox + pad - box_x) ~y:(oy + pad - box_y) f.image;
      })
    region

let test_chamber_in_the_box _ =
  let frames = chamber_in_the_box () in
  match Eye_blink_sites.cut (ECM.of_frames frames) with
  | Error e -> assert_failure ("cut refused: " ^ e)
  | Ok c ->
      let at = placed_on frames.(0).image c in
      assert_that
        (covers c at chamber.pupil)
        (equal_to ~msg:"the cut covers the right pupil" true);
      assert_that c.open_score (ge (module Float_ord) Cut.min_open_score);
      assert_that c.closed_score (lt (module Float_ord) 0.8)

(* Console A's Genome room (Mewtwo), 2026-11-30, where the hand-cut crops
   were needed (#548): the player stands one tile lower, his eyes just above the
   Bike dialog's edge, and his breathing moves his cap and slides his face
   under that edge every 2.8 s. Clips of the capture box made by
   dev/reader_fixtures/eye_capture_clip.py from the wire logs of runs
   static-rng-testing-12 (pedestal: 100x146 at (46, 200), 57.0-58.6 and
   64.1-65.7 s) and -14 (chamber: 100x215 at (46, 130), 943.6-945.4 and
   950.8-952.6 s), each around two blinks seven ticks apart. The hand-cut crops
   (player_eye_genome_room.png, chamber_eye_genome_room.png) sit at the right
   eye; the left one is 33 pixels left of it. *)
type genome = {
  name : string;
  frame_h : int;
  right_eye : int * int;  (** the hand-cut crop's corner in the clip *)
  rolls : float list;  (** where the hand-cut crop dips, seconds *)
}

let genome_pedestal =
  {
    name = "genome_pedestal_capture";
    frame_h = 146;
    right_eye = (56, 106);
    rolls = [ 57.64; 64.73 ];
  }

let genome_chamber =
  {
    name = "genome_chamber_capture";
    frame_h = 215;
    right_eye = (58, 46);
    rolls = [ 944.23; 951.40 ];
  }

let eyes_apart = 33
let eye_reach = 6

let near_an_eye g (c : Cut.cut) =
  let rx, ry = g.right_eye in
  List.exists
    (fun (x, y) -> abs (c.x - x) <= eye_reach && abs (c.y - y) <= eye_reach * 2)
    [ (rx, ry); (rx - eyes_apart, ry) ]

let check_genome g _ =
  let frames = stacked_frames g.name ~frame_h:g.frame_h in
  match Eye_blink_sites.cut (ECM.of_frames frames) with
  | Error e -> assert_failure ("cut refused: " ^ e)
  | Ok c ->
      assert_that (near_an_eye g c) (equal_to ~msg:"the cut is on an eye" true);
      assert_that c.open_score (ge (module Float_ord) Cut.min_open_score);
      assert_that c.rolls
        (elements_are
           (List.map (float_equal ~epsilon:roll_tolerance_s) g.rolls))

(* The tick: the template's rolls over a minute of the Genome room fit one grid
   of 1.0225 s (the capture's clock), not of 1.017 s; Mewtwo's idle animation,
   every 3.0 s (2.95 ticks), passes gap by gap but fits no grid. *)
let rolls_of rolls = { EBF.runs = []; rolls }

let test_tick_fit _ =
  assert_that
    (EBF.check_rolls
       (rolls_of [ 57.64; 64.73; 81.03; 84.06; 85.10; 115.93; 116.95 ]))
    is_ok;
  assert_that
    (EBF.check_rolls
       (rolls_of
          [
            940.69;
            943.70;
            946.69;
            949.70;
            952.69;
            955.70;
            958.69;
            961.70;
            964.69;
            967.70;
            970.69;
            976.69;
            979.69;
            982.69;
            988.69;
            991.69;
            1000.69;
          ]))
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
           "console capture in the large box" >:: test_console_in_the_box;
           "console capture in the large box, a flicker beside"
           >:: test_console_with_flicker;
           "a flicker alone in the large box" >:: test_flicker_alone;
           "chamber (Soul room) in the large box" >:: test_chamber_in_the_box;
           "pedestal (Genome room) capture" >:: check_genome genome_pedestal;
           "chamber (Genome room) capture" >:: check_genome genome_chamber;
           "the tick fits a minute, not an idle animation" >:: test_tick_fit;
         ])
