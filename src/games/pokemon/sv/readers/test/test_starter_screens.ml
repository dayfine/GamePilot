(* 01.03-pick-starter's own readers (Tutorial_card, Menu_highlight) on console
   A's frames of the checkpoint's screens (English, 2026-11-30,
   images/starter): the auto-heal tutorial's card over the open menu, the menu
   lit on Bag over a bright sky and on the lead party card, Clavell's grey box
   and the overworld. Each frame reads as everything it shows; and each frame
   with its colors shifted as another capture card might show it
   (fixtures/starter.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. *)

open OUnit2
open Matchers
open Sv_readers

(* Everything the checkpoint's own readers read on one frame. *)
type reading = { tutorial : bool; menu_lit : bool } [@@deriving show]

let blank = { tutorial = false; menu_lit = false }

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  { tutorial = Tutorial_card.shown m; menu_lit = Menu_highlight.shown m }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let find_frame frames name =
  List.find_opt (fun (p, _) -> frame_name p = name) frames

let expected =
  [
    ("auto-heal-card-page-2", { tutorial = true; menu_lit = true });
    ("auto-heal-card-page-3", { tutorial = true; menu_lit = true });
    ("clavell-dialog", blank);
    ("menu-bag-over-sky", { blank with menu_lit = true });
    ("menu-party-card", { blank with menu_lit = true });
    ("overworld-after-swap", blank);
    ("overworld-battle-prompt", blank);
  ]

let frames = fixture "starter"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let frame_case (name, want) =
  name >:: fun _ ->
  match find_frame frames name with
  | None -> assert_failure ("no frame " ^ name)
  | Some (_, probes) ->
      assert_that (reading probes) (equal_to ~printer:show_reading want)

let shifted = fixture "starter.shifted"

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length frames))

let shifted_case (path, probes) =
  path >:: fun _ ->
  match find_frame frames (frame_name path) with
  | None -> assert_failure ("no original for " ^ path)
  | Some (_, original) ->
      assert_that (reading probes)
        (equal_to ~printer:show_reading (reading original))

let () =
  run_test_tt_main
    ("SV starter screens"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
         ]
         @ List.map frame_case expected
         @ List.map shifted_case shifted)
