(* Minimap_corridor on run frames (images/minimap-corridor): Scarlet's 19.03
   valley ride and walk of 2026-12-13 (testing-11 and -12, 640 wide), redacted
   to the probed rows. Seven show the valley's green band around the player,
   each listed with its offset and half width in 640-wide pixels and whether
   the player hugs the right wall there (by the frame's eye: the dot at the
   band's edge). Four hide the minimap (the main menu on foot and riding, a
   wild battle's start) and must read nothing. Shifted as another capture card
   might show them (fixtures/corridor.shifted.probes.jsonl, named
   <shift>/<frame>), every frame reads within 2 px of its listing and on the
   same side of a 0.6 ratio. The headroom between the smallest ratio of a
   frame at the wall and the largest of a centred one, and the fewest rows a
   band reads from against the most a hidden minimap reads, are printed. *)

open OUnit2
open Matchers
open Sv_readers

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let read probes = Minimap_corridor.read (measurements probes)

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

(* Offset and half width, 640-wide pixels (the 1080p reading over 3), and
   whether the player is at the wall. *)
let bands =
  [
    ("scarlet-1903-t11-000005-ride", (-0.42, 5.00, false));
    ("scarlet-1903-t11-000023-ride", (5.45, 5.00, true));
    ("scarlet-1903-t11-000029-walk", (5.07, 5.00, true));
    ("scarlet-1903-t11-000037-walk", (5.96, 5.50, true));
    ("scarlet-1903-t11-000058-walk", (2.15, 6.50, false));
    ("scarlet-1903-t12-000014-ride", (0.91, 4.50, false));
    ("scarlet-1903-t12-000051-walk", (5.90, 5.50, true));
  ]

let hidden =
  [
    "scarlet-1903-t11-000006-menu-on-foot";
    "scarlet-1903-t11-000025-menu-riding";
    "scarlet-1903-t12-000018-battle-intro";
    "scarlet-1903-t12-000021-battle-start";
  ]

let px_640 = 3.
let near_px = 0.5
let shifted_px = 2.
let wall_ratio = 0.6
let frames = fixture "corridor"
let shifted = fixture "corridor.shifted"
let shifts = 9
let listed = List.length bands + List.length hidden
let count_is n list _ = assert_that list (size_is n)
let is_listed name = List.mem_assoc name bands || List.mem name hidden

let in_640 (c : Minimap_corridor.t) =
  (c.offset_px /. px_640, c.half_width_px /. px_640)

let is_band ~px (offset, half, at_wall) =
  is_some_and (fun c ->
      let o, h = in_640 c in
      assert_that o (float_equal ~epsilon:px offset);
      assert_that h (float_equal ~epsilon:px half);
      assert_that
        (Float.abs (Minimap_corridor.ratio c) > wall_ratio)
        (equal_to at_wall))

let assert_reads ~px path probes =
  let name = frame_name path in
  match List.assoc_opt name bands with
  | Some band -> assert_that (read probes) (is_band ~px band)
  | None ->
      assert_that (is_listed name) (equal_to ~msg:(name ^ ": not listed") true);
      assert_that (read probes) is_none

let case ~px (path, probes) = path >:: fun _ -> assert_reads ~px path probes
let missing_probes _ = assert_that (read []) is_none

let ratio_is_offset_over_half_width _ =
  assert_that
    (Minimap_corridor.ratio { offset_px = -3.; half_width_px = 12. })
    (float_equal (-0.25))

type headroom = {
  fewest : int;  (** rows of a band *)
  most : int;  (** rows of a hidden minimap *)
  wall : float;  (** smallest |ratio| of a frame at the wall *)
  centred : float;  (** largest |ratio| of a centred frame *)
}

let add h name probes =
  let rows = Minimap_corridor.rows_read (measurements probes) in
  let ratio = Option.map Minimap_corridor.ratio (read probes) in
  match (List.assoc_opt name bands, ratio) with
  | Some (_, _, true), Some r ->
      {
        h with
        fewest = min h.fewest rows;
        wall = Float.min h.wall (Float.abs r);
      }
  | Some (_, _, false), Some r ->
      {
        h with
        fewest = min h.fewest rows;
        centred = Float.max h.centred (Float.abs r);
      }
  | Some _, None -> { h with fewest = min h.fewest rows }
  | None, _ -> { h with most = max h.most rows }

let headroom_of set =
  List.fold_left
    (fun h (path, probes) -> add h (frame_name path) probes)
    { fewest = max_int; most = 0; wall = Float.infinity; centred = 0. }
    set

let headroom _ =
  let print what set =
    let h = headroom_of set in
    Printf.printf
      "minimap corridor (%s): fewest band rows %d, most hidden rows %d (limit \
       8); ratio at the wall >= %.2f, centred <= %.2f (limit %.1f)\n"
      what h.fewest h.most h.wall h.centred wall_ratio
  in
  print "frames" frames;
  print "shifted" shifted

let () =
  run_test_tt_main
    ("SV minimap corridor"
    >::: [
           "every frame listed" >:: count_is listed frames;
           "every frame shifted 9 ways" >:: count_is (shifts * listed) shifted;
           "no probes, no band" >:: missing_probes;
           "ratio is offset over half width" >:: ratio_is_offset_over_half_width;
           "headroom" >:: headroom;
         ]
         @ List.map (case ~px:near_px) frames
         @ List.map (case ~px:shifted_px) shifted)
