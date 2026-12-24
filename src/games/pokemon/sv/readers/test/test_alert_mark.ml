(* Sv_readers.Alert_mark over every Overworld scene frame (scenes/overworld,
   probed into fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/overworld.shifted.probes.jsonl): ten Area Zero overworld frames with a
   "!" over a wild Pokémon and 39 frames with none (the player's red pack, a "?"
   over a Pokémon, a battle's red flash, a companion in red, Orthworm chases,
   starter/map-tutorial/settings overworld frames). Then over
   images/alert-mark-shade and its shifts: five Area Zero frames with the mark
   in the shade, over dark rock or far off, two with it in a cave, and four cave
   frames with the red pack or red hair and no mark. And over hand-made blobs,
   for the rule itself. *)
open OUnit2
open Matchers
module Alert_mark = Sv_readers.Alert_mark
module Scenes = Reader_test_scenes

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let shifted = fixture "overworld.shifted"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* A shift moves a bar's edge by a pixel or two; a run frame's pixel is three
   of the 1080p frame's. *)
let near = (6., 8.)

(* Where the middle of the mark's bar is in each frame, in pixels of the
   1920x1080 frame; [None] for a frame with no mark. *)
let expected =
  [
    ("alert-girafarig-right", Some (1369., 310.));
    ("alert-girafarig-right-later", Some (1516., 354.));
    ("alert-far-small", Some (840., 264.));
    ("alert-far-small-later", Some (774., 260.));
    ("alert-burst-large", Some (1179., 224.));
    ("alert-large-later", Some (1250., 285.));
    ("alert-left", Some (599., 276.));
    ("alert-at-left-edge", Some (67., 232.));
    ("alert-run-burst-on-cliff", Some (698., 333.));
    ("alert-run-burst-largest", Some (1020., 228.));
    ("none-pack-on-grass", None);
    ("none-pack-on-rock", None);
    ("none-pack-arm-out", None);
    ("none-question-mark-far", None);
    ("none-question-mark-low", None);
    ("none-question-mark-left", None);
    ("none-question-mark-herd", None);
    ("none-overworld", None);
    ("none-stream", None);
    ("none-herd-calm", None);
    ("none-falling", None);
    ("none-black", None);
    ("none-run-nemona", None);
    ("none-run-azumarill", None);
    ("none-run-pack-arm-up", None);
    ("none-run-battle-flash", None);
    ("none-run-pack-ledge", None);
    ("none-run-pack-at-edge", None);
    ("bedroom", None);
    ("bedroom-dressed", None);
    ("overworld-after-swap", None);
    ("overworld-battle-prompt", None);
    ("overworld-mailbox", None);
    ("overworld-path", None);
    ("scarlet-end-1", None);
    ("scarlet-end-2", None);
    ("scarlet-end-3", None);
    ("scarlet-end-4", None);
    ("scarlet-sunlit-ground", None);
    ("stairs-below", None);
    ("stairs-climbing", None);
    ("stairs-top", None);
    ("stairs-walking", None);
    ("upstairs-walking", None);
    ("violet-chase-field", None);
    ("violet-missed-look", None);
    ("violet-missed-rain-on-foot", None);
    ("violet-missed-wall-riding", None);
    ("violet-sunlit-sand", None);
  ]

let shifts = 9

let nearest probes =
  match Alert_mark.marks (measurements probes) with
  | [] -> None
  | m :: _ -> Some (Alert_mark.centre m)

let point_text = function
  | Some (x, y) -> Printf.sprintf "%.0f,%.0f" x y
  | None -> "none"

let close_to want got =
  match (want, got) with
  | None, None -> true
  | Some (wx, wy), Some (gx, gy) ->
      Float.abs (wx -. gx) <= fst near && Float.abs (wy -. gy) <= snd near
  | _ -> false

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let overworld_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    let got = nearest frame.probes in
    if close_to want got then Ok ()
    else
      Error
        (Printf.sprintf "mark at %s, expected %s" (point_text got)
           (point_text want))
  in
  match Scenes.check_theme ~theme:"overworld" ~frames ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let shifted_case (path, probes) =
  path >:: fun _ ->
  let want = List.assoc (frame_name path) expected in
  let got = nearest probes in
  assert_bool
    (Printf.sprintf "%s: mark at %s, expected %s" path (point_text got)
       (point_text want))
    (close_to want got)

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

(* Frames of images/alert-mark-shade, all 640 wide. *)
let shade_expected =
  [
    ("mark-flier-over-rock", Some (1610., 213.));
    ("mark-shaded-slope", Some (1538., 423.));
    ("mark-shaded-near-beam", Some (1649., 386.));
    ("mark-beside-boulder", Some (845., 369.));
    ("mark-shaded-herd", Some (1385., 272.));
    ("mark-cave-over-doduo", Some (954., 526.));
    ("mark-cave-over-dudunsparce", Some (196., 592.));
    ("none-cave-red-hair-near", None);
    ("none-cave-pack-running", None);
    ("none-cave-red-hair-edge", None);
    ("none-cave-pack-side", None);
  ]

let shade_frames = fixture "alert-mark-shade"
let shade_shifted = fixture "alert-mark-shade.shifted"

let mark_middle = function
  | None -> is_none
  | Some (x, y) ->
      is_some_and
        (pair
           (float_equal ~epsilon:(fst near) x)
           (float_equal ~epsilon:(snd near) y))

let shade_case (path, probes) =
  path >:: fun _ ->
  assert_that (nearest probes)
    (mark_middle (List.assoc (frame_name path) shade_expected))

(* Saved 640 wide, a far mark's bar is three pixels across, and a shift can take
   one of them away: those are counted together. The nearest marks and the
   frames with none hold under every shift. *)
let holds_shifted (path, _) =
  match frame_name path with
  | "mark-shaded-near-beam" | "mark-cave-over-dudunsparce" -> true
  | name -> List.assoc name shade_expected = None

(* 19 of the 45 as measured; 10 with the range as it was before the shade's
   marks. *)
let min_far_shifted = 19

let far_marks_shifted _ =
  let far = List.filter (fun f -> not (holds_shifted f)) shade_shifted in
  let found =
    List.filter
      (fun (path, probes) ->
        close_to (List.assoc (frame_name path) shade_expected) (nearest probes))
      far
  in
  let n = List.length found in
  Printf.printf "alert marks 640 wide, shaded, shifted: %d of %d read\n%!" n
    (List.length far);
  assert_that n (ge (module Int_ord) min_far_shifted)

(* How near the frames without a mark and their shifts come to one, and the
   weakest mark as saved, for each set, in the reader's own measure: 1 is its
   limit. *)
let report_headroom () =
  let wanted = expected @ shade_expected in
  let of_kind marked frames =
    List.filter
      (fun (path, _) -> List.assoc (frame_name path) wanted <> None = marked)
      frames
    |> List.map (fun (path, probes) ->
           (Alert_mark.likeness (measurements probes), path))
  in
  let overworld =
    match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
    | Error _ -> []
    | Ok frames ->
        List.filter_map
          (fun (f : Scenes.scene_frame) ->
            if f.theme = "overworld" then Some (f.name, f.probes) else None)
          frames
  in
  let print set plain shifted =
    let weakest, mark = List.fold_left min (infinity, "") (of_kind true plain)
    and strongest, other =
      List.fold_left max (0., "") (of_kind false (plain @ shifted))
    in
    Printf.printf
      "alert marks, %s: weakest mark %.2f (%s), strongest none %.2f (%s, \
       shifts too), limit 1\n\
       %!"
      set weakest mark strongest other
  in
  print "overworld" overworld shifted;
  print "shade and cave" shade_frames shade_shifted

let every_shade_frame _ =
  let n = List.length shade_expected in
  assert_that (List.length shade_frames) (equal_to ~printer:string_of_int n);
  assert_that
    (List.length shade_shifted)
    (equal_to ~printer:string_of_int (shifts * n))

let blob ?(ground = 0.85) ?(fill = 0.82) (x, y) (w, h) : Wire.Blob_find.blob =
  {
    filter = 0;
    x;
    y;
    w;
    h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = Some ground;
  }

let read blobs =
  Alert_mark.marks (measurements [ ("sv.alert_mark", Wire.Find { blobs }) ])

let count blobs = List.length (read blobs)
let bar = blob (1362., 286.) (14., 49.)
let one = equal_to ~printer:string_of_int 1
let none = equal_to ~printer:string_of_int 0
let a_bar_is_a_mark _ = assert_that (count [ bar ]) one

(* The dot under the bar is its own blob, as wide as tall. *)
let the_dot_is_not _ =
  assert_that (count [ bar; blob (1364., 342.) (9., 10.) ]) one

(* The player's pack as drive 4 showed it: as solid as a bar, no white around
   it; and beside the jacket's sleeve, ragged. *)
let the_pack_is_not _ =
  assert_that
    (count [ blob ~fill:0.82 ~ground:0.28 (1020., 640.) (12., 38.) ])
    none;
  assert_that
    (count [ blob ~fill:0.58 ~ground:0.63 (984., 617.) (11., 32.) ])
    none

(* A ringed, solid bar on the pack, as a run frame read it, is not a mark; the
   same bar over a Pokémon's head, higher up, is. *)
let a_ringed_bar_on_the_pack_is_not _ =
  assert_that (count [ blob (944., 698.) (12., 32.) ]) none;
  assert_that (count [ blob (944., 300.) (12., 32.) ]) one

let too_small_is_not _ =
  assert_that (count [ blob (500., 300.) (6., 20.) ]) none

let cut_by_the_edge_is_not _ =
  assert_that (count [ blob (0., 624.) (12., 63.) ]) none;
  assert_that (count [ blob (1908., 624.) (12., 63.) ]) none

let a_wide_shape_is_not _ =
  assert_that (count [ blob (500., 300.) (40., 60.) ]) none

let no_ring_asked_is_not _ =
  assert_that (count [ { bar with ground = None } ]) none

let tallest_first _ =
  let far = blob (300., 250.) (10., 37.) in
  let heights =
    List.map (fun (m : Alert_mark.mark) -> m.h) (read [ far; bar ])
  in
  assert_that heights (equal_to [ 49.; 37. ])

let centre_is_the_bars_middle _ =
  match read [ bar ] with
  | [ m ] -> assert_that (Alert_mark.centre m) (equal_to (1369., 310.5))
  | _ -> assert_failure "one mark expected"

let no_probe _ =
  assert_that (List.length (Alert_mark.marks (measurements []))) none

let () =
  report_headroom ();
  run_test_tt_main
    ("alert_mark"
    >::: [
           "overworld theme expectations" >:: overworld_theme;
           "every overworld frame shifted 9 ways" >:: every_frame_shifted;
           "shifted frames" >::: List.map shifted_case shifted;
           "every shaded frame has an expectation" >:: every_shade_frame;
           "marks in the shade" >::: List.map shade_case shade_frames;
           "cave frames and a near mark in the shade, shifted"
           >::: List.map shade_case (List.filter holds_shifted shade_shifted);
           "far marks in the shade, shifted" >:: far_marks_shifted;
           "a solid bar ringed by white is a mark" >:: a_bar_is_a_mark;
           "the dot under it is not a second mark" >:: the_dot_is_not;
           "the player's pack is not a mark" >:: the_pack_is_not;
           "a ringed bar on the pack is not a mark"
           >:: a_ringed_bar_on_the_pack_is_not;
           "a speck is not a mark" >:: too_small_is_not;
           "a shape the frame's side cuts is not a mark"
           >:: cut_by_the_edge_is_not;
           "a wide shape is not a mark" >:: a_wide_shape_is_not;
           "a blob with no ring measured is not a mark" >:: no_ring_asked_is_not;
           "marks are listed tallest first" >:: tallest_first;
           "a mark's centre is its bar's middle" >:: centre_is_the_bars_middle;
           "no probe, no mark" >:: no_probe;
         ])
