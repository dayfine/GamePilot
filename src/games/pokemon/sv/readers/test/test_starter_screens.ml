(* 01.03-pick-starter's own readers (Tutorial_card, Menu_highlight, Dialog_box)
   on every Overworld scene frame (scenes/overworld, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/overworld.shifted.probes.jsonl), plus 01.03-pick-starter's
   remaining non-overworld frames (images/starter,
   fixtures/starter*.probes.jsonl: the auto-heal tutorial's card over the open
   menu, the menu lit on Bag over a bright sky and on the lead party card, and
   Clavell's grey box). *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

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

let overworld_expected =
  [
    ("alert-at-left-edge", blank);
    ("alert-burst-large", blank);
    ("alert-far-small", blank);
    ("alert-far-small-later", blank);
    ("alert-girafarig-right", blank);
    ("alert-girafarig-right-later", blank);
    ("alert-large-later", blank);
    ("alert-left", blank);
    ("alert-run-burst-largest", blank);
    ("alert-run-burst-on-cliff", blank);
    ("bedroom", blank);
    ("bedroom-dressed", blank);
    ("none-black", blank);
    ("none-falling", blank);
    ("none-herd-calm", blank);
    ("none-meadow", blank);
    ("none-pack-arm-out", blank);
    ("none-pack-on-grass", blank);
    ("none-pack-on-rock", blank);
    ("none-question-mark-far", blank);
    ("none-question-mark-herd", blank);
    ("none-question-mark-left", blank);
    (* Known false positive: sunlit grass at both edges reads as the tutorial
       card's cream (previously listed under alert-mark in cross-reader
       negatives). *)
    ("none-question-mark-low", { blank with tutorial = true });
    ("none-run-azumarill", blank);
    ("none-run-battle-flash", blank);
    ("none-run-nemona", blank);
    ("none-run-pack-arm-up", blank);
    ("none-run-pack-at-edge", blank);
    ("none-run-pack-ledge", blank);
    ("none-stream", blank);
    ("overworld-after-swap", blank);
    ("overworld-battle-prompt", blank);
    ("overworld-mailbox", blank);
    ("overworld-path", blank);
    ("scarlet-end-1", blank);
    ("scarlet-end-2", blank);
    ("scarlet-end-3", blank);
    ("scarlet-end-4", blank);
    ("scarlet-sunlit-ground", blank);
    ("stairs-below", blank);
    ("stairs-climbing", blank);
    ("stairs-top", blank);
    ("stairs-walking", blank);
    ("upstairs-walking", blank);
    ("violet-chase-field", blank);
    ("violet-missed-look", blank);
    ("violet-missed-rain-on-foot", blank);
    ("violet-missed-wall-riding", blank);
    ("violet-sunlit-sand", blank);
  ]

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let overworld_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    let got = reading frame.probes in
    if got = want then Ok ()
    else
      Error
        (Printf.sprintf "expected %s, got %s" (show_reading want)
           (show_reading got))
  in
  match
    Scenes.check_theme ~theme:"overworld" ~frames ~expected:overworld_expected
      ~check
  with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let overworld_shifted = fixture "overworld.shifted"

let every_overworld_shifted _ =
  assert_that
    (List.length overworld_shifted)
    (equal_to ~printer:string_of_int (9 * List.length overworld_expected))

(* Non-starter overworld frames whose sunlit grass or sand enters
   Tutorial_card's cream range under colour shifts; menu_lit and dialog still
   stay false / No_dialog. *)
let shifted_tutorial_false_positives =
  [
    "none-herd-calm";
    "none-question-mark-low";
    "none-stream";
    "violet-sunlit-sand";
  ]

let overworld_shifted_case (path, probes) =
  path >:: fun _ ->
  let name = frame_name path in
  match List.assoc_opt name overworld_expected with
  | None -> assert_failure ("no expectation for " ^ name)
  | Some want ->
      let got = reading probes in
      if List.mem name shifted_tutorial_false_positives then
        assert_that
          { got with tutorial = want.tutorial }
          (equal_to ~printer:show_reading want)
      else assert_that got (equal_to ~printer:show_reading want)

let expected =
  [
    ("auto-heal-card-page-2", { blank with tutorial = true; menu_lit = true });
    ("auto-heal-card-page-3", { blank with tutorial = true; menu_lit = true });
    ("clavell-dialog", { blank with dialog = Printing });
    ("menu-bag-over-sky", { blank with menu_lit = true });
    ("menu-party-card", { blank with menu_lit = true });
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
           "overworld theme expectations" >:: overworld_theme;
           "every overworld frame shifted 9 ways" >:: every_overworld_shifted;
           "every non-overworld starter frame has an expectation"
           >:: every_frame_expected;
           "every non-overworld starter frame shifted 9 ways"
           >:: every_frame_shifted;
           "a white stair is no grey box" >:: white_stair;
           "Blueberry's lit party card is the menu"
           >:: test_blueberry_party_card;
           "a long name over the lit party card is the menu"
           >:: test_long_name_party_card;
         ]
         @ List.map overworld_shifted_case overworld_shifted
         @ List.map frame_case expected
         @ List.map shifted_case shifted)
