(* Ride_indicator on every Main Menu scene frame (scenes/main_menu, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/main_menu.shifted.probes.jsonl), plus console A's redacted frames
   (2026-12-05, images/ride, each
   redacted to the probed boxes): the main menu on foot, right after a fly and
   riding, in Scarlet (Traditional Chinese) and Violet (English); the overworld
   on the Blueberry bridge with no menu, and the same spot right after Plus,
   where the game refuses the ride with a dialog ("no ride here"), which
   Dialog_box reads. Each frame with its colours shifted as another capture
   card might show it (fixtures/ride.shifted.probes.jsonl, regen_fixture.sh),
   named <shift>/<frame>, reads as the frame itself. The strip's headroom
   against the reader's limits is printed. *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

type travel = Ride_indicator.t = On_foot | Riding [@@deriving show]
type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]
type reading = { travel : travel option; dialog : dialog } [@@deriving show]

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let reading probes =
  let m = measurements probes in
  { travel = Ride_indicator.read m; dialog = Dialog_box.read m }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let menu travel = { travel = Some travel; dialog = No_dialog }

let expected =
  [
    ("scarlet-foot-menu", menu On_foot);
    ("scarlet-afterfly-menu", menu On_foot);
    ("scarlet-ride-menu", menu Riding);
    ("violet-foot-menu", menu On_foot);
    ("violet-afterfly-menu", menu On_foot);
    ("violet-ride-menu", menu Riding);
    ("scarlet-bridge-overworld", { travel = None; dialog = No_dialog });
    ("scarlet-mount-refused", { travel = None; dialog = Finished });
  ]

let frames = fixture "ride"
let shifted = fixture "ride.shifted"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (List.assoc_opt (frame_name path) expected)
    (is_some_and (equal_to ~printer:show_reading (reading probes)))

let strip probes =
  Switch.Solid_color.stats (measurements probes) "sv.ride_indicator"

let stats_of travel =
  List.filter_map
    (fun (path, probes) ->
      match List.assoc_opt (frame_name path) expected with
      | Some { travel = Some t; _ } when t = travel -> strip probes
      | _ -> None)
    (frames @ shifted)

let fold f init xs = List.fold_left f init xs

(* On foot: the most the strip's channels sum to (limit 250); riding: the
   least red, green and red over blue (limits 200, 200, 40); both: the most
   the stddevs sum to (limit 30). *)
let headroom _ =
  let open Switch.Solid_color in
  let foot = stats_of On_foot and ride = stats_of Riding in
  let max_by f = fold (fun a s -> Float.max a (f s)) 0. in
  let min_by f = fold (fun a s -> Float.min a (f s)) Float.infinity in
  let foot_sum = max_by (fun s -> sum s.mean) foot
  and ride_rg = min_by (fun s -> Float.min s.mean.r s.mean.g) ride
  and ride_rb = min_by (fun s -> s.mean.r -. s.mean.b) ride
  and spread = max_by (fun s -> sum s.stddev) (foot @ ride) in
  Printf.printf
    "ride indicator: on foot sum <= %.1f (limit 250), riding red/green >= %.1f \
     (limit 200), red over blue >= %.1f (limit 40), stddev sum <= %.1f (limit \
     30)\n"
    foot_sum ride_rg ride_rb spread;
  assert_that
    (List.length foot, List.length ride)
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "%d on foot, %d riding" a b)
       (40, 20))

let main_menu_expected =
  let none = { travel = None; dialog = No_dialog } in
  [
    ("auto-heal-card-page-2", none);
    ("auto-heal-card-page-3", none);
    ("main-menu-dark-background", menu On_foot);
    ("main-menu-on-options", none);
    ("main-menu-on-save", none);
    ("main-menu", menu Riding);
    ("menu-bag-over-sky", none);
    ("menu-party-card", none);
    ("save-prompt-on-yes", { none with dialog = Printing });
    ("save-yes-no", { travel = Some On_foot; dialog = Printing });
    ("saved-message", { none with dialog = Finished });
    ("saving", { none with dialog = Printing });
  ]

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let main_menu_theme _ =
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
    Scenes.check_theme ~theme:"main_menu" ~frames ~expected:main_menu_expected
      ~check
  with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let main_menu_shifted = fixture "main_menu.shifted"

let every_main_menu_shifted _ =
  assert_that
    (List.length main_menu_shifted)
    (equal_to ~printer:string_of_int (9 * List.length main_menu_expected))

let main_menu_shifted_case (path, probes) =
  path >:: fun _ ->
  let name = frame_name path in
  match List.assoc_opt name main_menu_expected with
  | None -> assert_failure ("no expectation for " ^ name)
  | Some want ->
      assert_that (reading probes) (equal_to ~printer:show_reading want)

let () =
  run_test_tt_main
    ("SV ride indicator"
    >::: [
           "main_menu theme expectations" >:: main_menu_theme;
           "every main_menu scene frame shifted 9 ways"
           >:: every_main_menu_shifted;
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map main_menu_shifted_case main_menu_shifted
         @ List.map case frames @ List.map case shifted)
