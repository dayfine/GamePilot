(* 01.03-pick-starter's own readers (Tutorial_card, Menu_highlight) on console
   A's frames of the checkpoint's screens (English, 2026-11-30,
   images/starter): the auto-heal tutorial's card over the open menu, the menu
   lit on Bag over a bright sky and on the lead party card, Clavell's grey box,
   the overworld and the white stairs to Nemona's house (no dialog box). Each
   frame reads as everything it shows; and each frame with its colors shifted
   as another capture card might show it (fixtures/starter.shifted.probes.jsonl,
   regen_fixture.sh), named <shift>/<frame>, reads as the frame itself. *)

open OUnit2
open Matchers
open Sv_readers

(* Everything the checkpoint's own readers read on one frame. *)
type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]

type reading = { tutorial : bool; menu_lit : bool; dialog : dialog }
[@@deriving show]

let blank = { tutorial = false; menu_lit = false; dialog = No_dialog }

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  {
    tutorial = Tutorial_card.shown m;
    menu_lit = Menu_highlight.shown m;
    dialog = Dialog_box.read m;
  }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let find_frame frames name =
  List.find_opt (fun (p, _) -> frame_name p = name) frames

let expected =
  [
    ("auto-heal-card-page-2", { blank with tutorial = true; menu_lit = true });
    ("auto-heal-card-page-3", { blank with tutorial = true; menu_lit = true });
    ("clavell-dialog", { blank with dialog = Printing });
    ("menu-bag-over-sky", { blank with menu_lit = true });
    ("menu-party-card", { blank with menu_lit = true });
    ("overworld-after-swap", blank);
    ("overworld-battle-prompt", blank);
    ("stairs-below", blank);
    ("stairs-climbing", blank);
    ("stairs-top", blank);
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

(* Run 11's wire log at 62.47 s (console A, 2026-11-30): the band and the arrow
   on a white stair in the sun, the closest the stairs came to a grey box. *)
let white_stair _ =
  let probes : (string * Wire.probe_result) list =
    [
      ( "sv.dialog_band",
        Color_stats
          {
            mean = { r = 244.48; g = 253.27; b = 253.76 };
            stddev = { r = 8.81; g = 5.43; b = 1.34 };
          } );
      ( "sv.dialog_arrow",
        Color_count
          { fraction = 1.0; mean = Some { r = 247.69; g = 255.0; b = 253.39 } }
      );
      ("sv.dialog_navy_arrow", Color_count { fraction = 0.0; mean = None });
    ]
  in
  assert_that (reading probes) (equal_to ~printer:show_reading blank)

(* The lead party card lit at Blueberry Academy (02.15's end, console A,
   2026-12-05): solid yellow with a spread of 10 to 11; the menu fading in reads
   a spread of 53 and stays shut. *)
let test_blueberry_party_card _ =
  let party mean sd : Effects.measurements =
    {
      seq = 1;
      t_ms = 0.;
      probes =
        [
          ( "sv.menu_party",
            Wire.Color_stats { mean; stddev = { r = sd; g = sd; b = sd /. 4. } }
          );
        ];
    }
  in
  assert_that
    (Menu_highlight.shown (party { r = 248.; g = 206.; b = 0. } 4.9))
    (equal_to true);
  assert_that
    (Menu_highlight.shown (party { r = 209.; g = 194.; b = 42. } 24.))
    (equal_to false)

(* Skeledirge's long name and icon over the lead card's strip (02.25
   testing-10, 2026-12-06, Scarlet, zh-Hant): uneven, but no blue. *)
let test_long_name_party_card _ =
  let m : Effects.measurements =
    {
      seq = 1;
      t_ms = 0.;
      probes =
        [
          ( "sv.menu_party",
            Wire.Color_stats
              {
                mean = { r = 203.; g = 156.; b = 14. };
                stddev = { r = 60.; g = 60.; b = 50. };
              } );
        ];
    }
  in
  assert_that (Menu_highlight.shown m) (equal_to true)

let () =
  run_test_tt_main
    ("SV starter screens"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "a white stair is no grey box" >:: white_stair;
           "Blueberry's lit party card is the menu"
           >:: test_blueberry_party_card;
           "a long name over the lit party card is the menu"
           >:: test_long_name_party_card;
         ]
         @ List.map frame_case expected
         @ List.map shifted_case shifted)
