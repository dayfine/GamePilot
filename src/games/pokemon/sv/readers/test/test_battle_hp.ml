(* Sv_readers.Battle_hp: classifies green HP as healthy (false), yellow/red/
   sliver HP as low (true), and a missing probe as false; reads the bar's lit
   share as the HP left.

   Fakes: [frame_with] constructs synthetic [Wire.Color_stats] probe results
   standing in for the daemon's [sv.battle_hp_left] box probe.

   Frames: console A's 1080p captures of the action menu (images/battle-hp,
   each redacted to the bar's probed box): Scarlet in Traditional Chinese in
   Kofu's battle (07.07, 2026-12-09) at 136, 96, 88, 48 and 28 of 136 HP and
   the dialog after it (no card), and failure frames of 2026-12-03 to 12-07
   at 9/38, 81/108, 122/130 and 126/126, each frame's HP read off its own
   digits and named in its file. Each reads its HP over max within 0.01, and
   each with its colours shifted as another capture card might show it
   (fixtures/battle-hp.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, within 0.02. The worst error is printed. *)

open OUnit2
open Matchers
open Sv_readers

let stats (r, g, b) : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = 2.; g = 2.; b = 2. } }

let frame_with rgb : Wire.frame =
  { seq = 1; t_ms = 0.; probes = [ ("sv.battle_hp_left", stats rgb) ] }

let empty_frame : Wire.frame = { seq = 1; t_ms = 0.; probes = [] }

let test_hp_colors _ =
  assert_that
    (Battle_hp.is_low (frame_with (39., 215., 36.)))
    (equal_to ~printer:string_of_bool false);
  assert_that
    (Battle_hp.is_low (frame_with (247., 153., 11.)))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Battle_hp.is_low (frame_with (169., 74., 83.)))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Battle_hp.is_low (frame_with (89., 60., 79.)))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Battle_hp.is_low empty_frame)
    (equal_to ~printer:string_of_bool false)

let bar_frame ~green ~warm : Wire.frame =
  let share f = Wire.Color_count { fraction = f; mean = None } in
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ("sv.battle_hp_bar_green", share green);
        ("sv.battle_hp_bar_warm", share warm);
      ];
  }

let fraction = function
  | None -> "None"
  | Some f -> Printf.sprintf "Some %.3f" f

let test_bar_fraction _ =
  let read ~green ~warm = Battle_hp.fraction (bar_frame ~green ~warm) in
  (* Green and warm shares add up, capped at a full bar. *)
  assert_that
    (read ~green:0.854 ~warm:0.)
    (equal_to ~printer:fraction (Some 0.854));
  assert_that
    (read ~green:0. ~warm:0.289)
    (equal_to ~printer:fraction (Some 0.289));
  assert_that (read ~green:0.7 ~warm:0.5) (equal_to ~printer:fraction (Some 1.));
  assert_that (Battle_hp.fraction empty_frame) (equal_to ~printer:fraction None)

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frames = fixture "battle-hp"
let shifted = fixture "battle-hp.shifted"

(* Each frame's HP and max, off the digits beside its bar; [None] where no
   card shows. *)
let expected : (string * (int * int) option) list =
  [
    ("scarlet-kofu-veluza-136-of-136", Some (136, 136));
    ("scarlet-kofu-veluza-96-of-136", Some (96, 136));
    ("scarlet-kofu-wugtrio-88-of-136", Some (88, 136));
    ("scarlet-kofu-crabominable-48-of-136", Some (48, 136));
    ("scarlet-kofu-crabominable-28-of-136", Some (28, 136));
    ("scarlet-kofu-no-card-dialog", None);
    ("olive-roll-9-of-38", Some (9, 38));
    ("fire-base-gate-81-of-108", Some (81, 108));
    ("ride-to-orthworm-122-of-130", Some (122, 130));
    ("iono-126-of-126", Some (126, 126));
  ]

let frame_name path = Filename.remove_extension (Filename.basename path)

let truth path =
  match List.assoc_opt (frame_name path) expected with
  | Some (Some (hp, max)) -> Some (float_of_int hp /. float_of_int max)
  | Some None -> Some 0.
  | None -> None

let measurements probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let frame_tolerance = 0.01
let shifted_tolerance = 0.02

let error (path, probes) =
  match (truth path, Battle_hp.fraction (measurements probes)) with
  | Some t, Some got -> Some (Float.abs (got -. t))
  | _ -> None

let case ~tolerance (path, probes) =
  path >:: fun _ ->
  let got = Battle_hp.fraction (measurements probes) in
  match truth path with
  | None -> assert_failure (path ^ ": no expectation")
  | Some t -> assert_that got (is_some_and (float_equal ~epsilon:tolerance t))

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let worst l = List.fold_left Float.max 0. (List.filter_map error l)

let headroom _ =
  Printf.printf
    "battle hp: worst error %.3f on the frames (limit %.2f), %.3f shifted \
     (limit %.2f)\n"
    (worst frames) frame_tolerance (worst shifted) shifted_tolerance

let () =
  run_test_tt_main
    ("Sv_readers.Battle_hp"
    >::: [
           "the bar's lit share is the HP left" >:: test_bar_fraction;
           "classifies green, yellow, red, sliver, and missing"
           >:: test_hp_colors;
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map (case ~tolerance:frame_tolerance) frames
         @ List.map (case ~tolerance:shifted_tolerance) shifted)
