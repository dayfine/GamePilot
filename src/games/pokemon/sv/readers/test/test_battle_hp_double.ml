(* Sv_readers.Battle_hp's right card in a double: the partner's bar reads its
   lit share as the HP left.

   Frames: console A's 640-wide run frames at the action menu of Ryme's double
   (10.03 testing runs, 2026-12-10, images/battle-hp-double, each redacted to
   the bars' boxes), each right card's HP read off its own digits and named in
   its file: Talonflame from 9/109 to full, Gardevoir at 28/91 alone on the
   field (the left side fainted), and an empty right card (the partner fainted,
   nobody sent in yet), which reads 0. Each reads its HP over max within 0.025,
   and each with its colours shifted as another capture card might show it
   (fixtures/battle-hp-double.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, within 0.05. A card still sliding in reads far too low
   (Ryme testing-9's frame 412: a full 91/91 bar read 0.18), so a reader of the
   menu waits for the bar to settle ({!Sv_actions.Settled_hp_bar}). The worst
   error is printed. *)

open OUnit2
open Matchers
open Sv_readers

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frames = fixture "battle-hp-double"
let shifted = fixture "battle-hp-double.shifted"

(* Each frame's right card HP and max, off its digits; [None]: the card is
   empty. *)
let expected : (string * (int * int) option) list =
  [
    ("ryme-talonflame-106-of-106", Some (106, 106));
    ("ryme-talonflame-109-of-109", Some (109, 109));
    ("ryme-talonflame-72-of-106", Some (72, 106));
    ("ryme-talonflame-75-of-109", Some (75, 109));
    ("ryme-talonflame-75-of-109-lead-7-of-91", Some (75, 109));
    ("ryme-talonflame-30-of-106", Some (30, 106));
    ("ryme-talonflame-16-of-106", Some (16, 106));
    ("ryme-talonflame-9-of-109", Some (9, 109));
    ("ryme-gardevoir-28-of-91-alone", Some (28, 91));
    ("ryme-right-card-empty", None);
  ]

let frame_name path = Filename.remove_extension (Filename.basename path)

let truth path =
  match List.assoc_opt (frame_name path) expected with
  | Some (Some (hp, max)) -> Some (float_of_int hp /. float_of_int max)
  | Some None -> Some 0.
  | None -> None

let measurements probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let frame_tolerance = 0.025
let shifted_tolerance = 0.05
let read probes = Battle_hp.partner_fraction (measurements probes)

let error (path, probes) =
  match (truth path, read probes) with
  | Some t, Some got -> Some (Float.abs (got -. t))
  | _ -> None

let case ~tolerance (path, probes) =
  path >:: fun _ ->
  match truth path with
  | None -> assert_failure (path ^ ": no expectation")
  | Some t ->
      assert_that (read probes) (is_some_and (float_equal ~epsilon:tolerance t))

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

(* The left card's probes do not answer for the right card's. *)
let test_partner_needs_its_own_probes _ =
  let share f = Wire.Color_count { fraction = f; mean = None } in
  let left_only =
    [
      ("sv.battle_hp_bar_green", share 0.9); ("sv.battle_hp_bar_warm", share 0.);
    ]
  in
  assert_that (read left_only) is_none

let worst l = List.fold_left Float.max 0. (List.filter_map error l)

let headroom _ =
  Printf.printf
    "battle hp (partner): worst error %.3f on the frames (limit %.3f), %.3f \
     shifted (limit %.2f)\n"
    (worst frames) frame_tolerance (worst shifted) shifted_tolerance

let () =
  run_test_tt_main
    ("Sv_readers.Battle_hp (partner)"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "the right card reads only its own probes"
           >:: test_partner_needs_its_own_probes;
           "headroom" >:: headroom;
         ]
         @ List.map (case ~tolerance:frame_tolerance) frames
         @ List.map (case ~tolerance:shifted_tolerance) shifted)
