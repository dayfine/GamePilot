(* Sv_readers.Curious_mark over real frames: console A's Scarlet in Area Zero's
   overworld, run frames of 2026-12-15 and 16 (960x540 as the runs saved them),
   fifteen with a "?" over a wild Pokémon (eight runs: Venomoth flying in, the
   mark over rock, grass, paving, fog and leaves, near and far) and sixteen
   with none (flowers, a friend's and the player's shoes, trees, the minimap,
   a subtitle, a battle's HP bar, the "!" over Venomoth, Venomoth close by, a
   mark the frame's side or top cuts), each also with its colours shifted nine
   ways as another capture card might show them. Then Alert_mark's frames in
   scenes/overworld (1080p): its four "?" frames read here, its "!" frames do not. And
   hand-made blobs, for the rule itself. The headroom between the weakest
   mark and the nearest shape that is none is printed. *)
open OUnit2
open Matchers
module Curious_mark = Sv_readers.Curious_mark

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let shift_of path = Filename.basename (Filename.dirname path)
let frames = fixture "curious-mark"
let shifted = fixture "curious-mark.shifted"
let alert_frames = fixture "curious-mark.alert-mark"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* A shift moves a hook's edge by a pixel or two; a run frame's pixel is two of
   the 1080p frame's. *)
let near = (8., 10.)

(* Where the middle of the nearest mark's hook is in each frame, in pixels of
   the 1920x1080 frame; [None] for a frame with no mark. *)
let expected =
  [
    ("q-venomoth-over-cliff", Some (1144., 287.));
    ("q-venomoth-high", Some (926., 124.));
    ("q-venomoth-turning", Some (801., 77.));
    ("q-on-rock-near", Some (1231., 440.));
    ("q-on-grass-near", Some (1337., 268.));
    ("q-at-left-tall", Some (57., 463.));
    ("q-before-tree", Some (1139., 63.));
    ("q-on-rock-ledge", Some (1512., 518.));
    ("q-on-paving", Some (1567., 581.));
    ("q-dark-rock", Some (837., 545.));
    ("q-cliff-grey", Some (787., 225.));
    ("q-fog-small", Some (180., 556.));
    ("q-behind-leaves", Some (43., 593.));
    ("q-far-small", Some (429., 426.));
    ("q-on-boulder", Some (1330., 348.));
    ("none-flower-stem", None);
    ("none-flowers", None);
    ("none-friend-shoe", None);
    ("none-player-shoes", None);
    ("none-tree", None);
    ("none-tree-branch", None);
    ("none-minimap", None);
    ("none-minimap-edge", None);
    ("none-subtitle", None);
    ("none-subtitle-player", None);
    ("none-battle-hp", None);
    ("none-alert-mark", None);
    ("none-venomoth-close", None);
    ("none-white-flowers", None);
    ("none-cut-by-right-edge", None);
    ("none-cut-by-top", None);
  ]

(* Alert_mark's frames: its "?" frames' nearest marks; every other frame reads
   none. *)
let alert_expected =
  [
    ("none-question-mark-far", Some (1738., 395.));
    ("none-question-mark-herd", Some (922., 293.));
    ("none-question-mark-left", Some (252., 381.));
    ("none-question-mark-low", Some (1696., 713.));
  ]

(* The shifted frames the reader gets wrong, held to this list so it only
   shrinks: under fog the far mark's green is pale and its hook breaks or
   fades under most shifts; a mark behind leaves has their green around it
   (stray) under three; the farthest mark's thin outline reads under 0.3 white
   under four; a darker capture thins the outline of a mark over the cliff's
   grey; and a less blue one makes a second mark on the boulder frame the
   taller. No shift makes a mark of a frame with none. *)
let known_wrong =
  [
    ("bminus12", "q-behind-leaves");
    ("bplus12", "q-behind-leaves");
    ("rplus12", "q-behind-leaves");
    ("bminus12", "q-far-small");
    ("bplus12", "q-far-small");
    ("gplus12", "q-far-small");
    ("rminus12", "q-far-small");
    ("bright90", "q-venomoth-over-cliff");
    ("bminus12", "q-on-boulder");
  ]
  @ List.map
      (fun s -> (s, "q-fog-small"))
      [
        "bplus12";
        "bright110";
        "bright90";
        "gminus12";
        "grey10";
        "rminus12";
        "rplus12";
      ]

let shifts = 9

let nearest probes =
  match Curious_mark.marks (measurements probes) with
  | [] -> None
  | m :: _ -> Some (Curious_mark.centre m)

let point_text = function
  | Some (x, y) -> Printf.sprintf "%.0f,%.0f" x y
  | None -> "none"

let close_to want got =
  match (want, got) with
  | None, None -> true
  | Some (wx, wy), Some (gx, gy) ->
      Float.abs (wx -. gx) <= fst near && Float.abs (wy -. gy) <= snd near
  | _ -> false

let right expected (path, probes) =
  let want =
    Option.value ~default:None (List.assoc_opt (frame_name path) expected)
  in
  (want, nearest probes)

let frame_case expected (path, probes) =
  path >:: fun _ ->
  let want, got = right expected (path, probes) in
  assert_bool
    (Printf.sprintf "%s: mark at %s, expected %s" path (point_text got)
       (point_text want))
    (close_to want got)

let known (path, _) = List.mem (shift_of path, frame_name path) known_wrong

let shifted_wrong _ =
  let wrong =
    List.filter
      (fun f ->
        let want, got = right expected f in
        not (close_to want got))
      shifted
  in
  let unlisted = List.filter (fun f -> not (known f)) wrong in
  assert_bool
    (String.concat "; "
       (List.map
          (fun (path, probes) ->
            Printf.sprintf "%s: %s" path (point_text (nearest probes)))
          unlisted))
    (unlisted = []);
  assert_that (List.length wrong)
    (equal_to ~printer:string_of_int (List.length known_wrong))

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected));
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

(* The weakest mark read and the strongest shape read as none, by the share
   of the ring that is white: the reader's narrowest test. *)
let headroom _ =
  let blobs =
    List.concat_map
      (fun (_, probes) ->
        Switch.Find_probe.read (measurements probes) "sv.curious_mark")
      frames
  in
  let marks =
    List.concat_map (fun (_, p) -> Curious_mark.marks (measurements p)) frames
  in
  let weakest =
    List.fold_left
      (fun a (m : Curious_mark.mark) -> Float.min a m.ring)
      1. marks
  in
  let not_read =
    List.filter
      (fun (b : Wire.Blob_find.blob) ->
        b.w >= 20. && b.h >= 24.
        && not
             (List.exists
                (fun (m : Curious_mark.mark) -> m.x = b.x && m.y = b.y)
                marks))
      blobs
  in
  let strongest =
    List.fold_left
      (fun a (b : Wire.Blob_find.blob) ->
        Float.max a (Option.value ~default:0. b.ground))
      0. not_read
  in
  Printf.printf
    "curious_mark headroom: weakest mark's ring %.2f, strongest other shape's \
     %.2f (the bar is 0.30; shapes are also judged by fill, stray and size)\n"
    weakest strongest;
  assert_bool "a mark read" (marks <> [])

let blob ?(ground = 0.45) ?(fill = 0.39) ?(stray = 0.08) (x, y) (w, h) :
    Wire.Blob_find.blob =
  {
    filter = 0;
    x;
    y;
    w;
    h;
    fill;
    stray = Some stray;
    score = None;
    overlap = None;
    ground = Some ground;
  }

let read blobs =
  Curious_mark.marks (measurements [ ("sv.curious_mark", Wire.Find { blobs }) ])

let count blobs = List.length (read blobs)
let hook = blob (1130., 250.) (28., 74.)
let one = equal_to ~printer:string_of_int 1
let none = equal_to ~printer:string_of_int 0
let a_hook_is_a_mark _ = assert_that (count [ hook ]) one

(* Leaves in the mark's green: green all around the shape. *)
let leaves_are_not _ =
  assert_that (count [ blob ~stray:0.9 (1130., 250.) (28., 74.) ]) none

(* A shoe's sole: no white ring, or too solid. *)
let a_shoe_is_not _ =
  assert_that (count [ blob ~ground:0.1 (1130., 250.) (28., 74.) ]) none;
  assert_that (count [ blob ~fill:0.6 (1130., 250.) (28., 74.) ]) none

let low_on_screen_is_not _ =
  assert_that (count [ blob (414., 790.) (24., 40.) ]) none

let too_small_is_not _ =
  assert_that (count [ blob (500., 300.) (18., 36.) ]) none

let cut_by_the_edge_is_not _ =
  assert_that (count [ blob (0., 400.) (40., 60.) ]) none;
  assert_that (count [ blob (1880., 400.) (40., 60.) ]) none;
  assert_that (count [ blob (900., 0.) (40., 60.) ]) none

let no_stray_asked_is_not _ =
  assert_that (count [ { hook with stray = None } ]) none

let tallest_first _ =
  let far = blob (300., 250.) (24., 30.) in
  let heights =
    List.map (fun (m : Curious_mark.mark) -> m.h) (read [ far; hook ])
  in
  assert_that heights (equal_to [ 74.; 30. ])

let centre_is_the_hooks_middle _ =
  match read [ hook ] with
  | [ m ] -> assert_that (Curious_mark.centre m) (equal_to (1144., 287.))
  | _ -> assert_failure "one mark expected"

let no_probe _ =
  assert_that (List.length (Curious_mark.marks (measurements []))) none

let () =
  run_test_tt_main
    ("curious_mark"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "frames" >::: List.map (frame_case expected) frames;
           "shifted frames: only the known misses" >:: shifted_wrong;
           "Alert_mark's frames"
           >::: List.map (frame_case alert_expected) alert_frames;
           "headroom" >:: headroom;
           "a hook ringed by white is a mark" >:: a_hook_is_a_mark;
           "leaves are not a mark" >:: leaves_are_not;
           "a shoe is not a mark" >:: a_shoe_is_not;
           "a shape low on the screen is not a mark" >:: low_on_screen_is_not;
           "a narrow shape is not a mark" >:: too_small_is_not;
           "a shape the frame's side cuts is not a mark"
           >:: cut_by_the_edge_is_not;
           "a blob with no stray measured is not a mark"
           >:: no_stray_asked_is_not;
           "marks are listed tallest first" >:: tallest_first;
           "a mark's centre is its hook's middle" >:: centre_is_the_hooks_middle;
           "no probe, no mark" >:: no_probe;
         ])
