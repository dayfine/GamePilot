(* 01.02-map-tutorial's readers (Dialog_box, Overworld, White_a_button,
   Map_screen, with Main_menu and Yes_no for its save) on console A's frames of
   the checkpoint's screens (English, 2026-11-30, images/map-tutorial): walking
   the house, Mom's and Clavell's grey boxes finished and printing, the Rotom
   Phone's card, the overworld, the map's tutorial, its rotating and fixed
   views and a place's menu; and Violet's "Switching between Maps" page,
   which the first map opened with two regions unlocked shows (2026-12-05). Each frame reads as everything it shows; and each
   frame with its colors shifted as another capture card might show it
   (fixtures/map-tutorial.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. *)

open OUnit2
open Matchers
open Sv_readers

type yes_no = Yes_no.t = On_yes | On_no | Not_shown [@@deriving show]
type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]

type map = Map_screen.t = Not_shown | Tutorial | Rotating | Fixed
[@@deriving show]

(* Everything the checkpoint's readers read on one frame. *)
type reading = {
  menu : int option;
  yes_no : yes_no;
  map : map;
  dialog : dialog;
  overworld : bool;
  white_a : bool;
}
[@@deriving show]

let blank : reading =
  {
    menu = None;
    yes_no = Yes_no.Not_shown;
    map = Map_screen.Not_shown;
    dialog = No_dialog;
    overworld = false;
    white_a = false;
  }

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  {
    menu = Main_menu.cursor m;
    yes_no = Yes_no.read m;
    map = Map_screen.read m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    white_a = White_a_button.shown m;
  }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let find_frame frames name =
  List.find_opt (fun (p, _) -> frame_name p = name) frames

let expected =
  [
    ("bedroom-dressed", blank);
    ("clavell-outside-printing", { blank with dialog = Printing });
    ("map-fixed", { blank with map = Fixed });
    ("map-place-menu", blank);
    ("map-rotating", { blank with map = Rotating });
    ("map-switch-tutorial", { blank with map = Tutorial });
    ("map-tutorial-page-1", { blank with map = Tutorial });
    ("map-tutorial-page-4", { blank with map = Tutorial });
    ("mom-finished", { blank with dialog = Finished });
    ("outside-finished", { blank with dialog = Finished });
    ("overworld-mailbox", { blank with overworld = true });
    ("overworld-path", { blank with overworld = true });
    ("rotom-phone-card", { blank with white_a = true });
    ("stairs-walking", blank);
    ("upstairs-walking", blank);
  ]

let frames = fixture "map-tutorial"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let frame_case (name, want) =
  name >:: fun _ ->
  match find_frame frames name with
  | None -> assert_failure ("no frame " ^ name)
  | Some (_, probes) ->
      assert_that (reading probes) (equal_to ~printer:show_reading want)

let shifted = fixture "map-tutorial.shifted"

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

(* Scarlet's map in Traditional Chinese (images/map-tutorial-zh-Hant), read
   with the zh-Hant rotate hint (旋轉地圖): rotating, then fixed. *)
let zh_hant = fixture "map-tutorial-zh-Hant"

let zh_hant_case (name, map) =
  "zh-Hant " ^ name >:: fun _ ->
  match find_frame zh_hant name with
  | None -> assert_failure ("no frame " ^ name)
  | Some (_, probes) ->
      assert_that (reading probes)
        (equal_to ~printer:show_reading { blank with map })

let overworld_accepts_yellow_ball _ =
  let ball_at ?(green = 210.) fraction : Effects.measurements =
    {
      seq = 1;
      t_ms = 0.;
      probes =
        [
          ( "sv.overworld_ball",
            Wire.Color_count
              { fraction; mean = Some { r = 250.; g = green; b = 28. } } );
        ];
    }
  in
  assert_that (Overworld.shown (ball_at 0.21)) (equal_to true);
  assert_that (Overworld.shown (ball_at 0.31)) (equal_to true);
  assert_that (Overworld.shown (ball_at 0.36)) (equal_to false);
  (* The Academy bench is within the ball's fraction but is more orange. *)
  assert_that (Overworld.shown (ball_at ~green:163. 0.21)) (equal_to false)

let () =
  run_test_tt_main
    ("SV map tutorial screens"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "overworld accepts the radar ball and rejects scenery"
           >:: overworld_accepts_yellow_ball;
         ]
         @ List.map frame_case expected
         @ List.map shifted_case shifted
         @ List.map zh_hant_case
             [ ("map-rotating", Rotating); ("map-fixed", Fixed) ])
