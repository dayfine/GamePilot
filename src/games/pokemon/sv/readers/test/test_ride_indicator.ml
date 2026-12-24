(* Ride_indicator on every Main Menu scene frame (scenes/main_menu, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/main_menu.shifted.probes.jsonl), plus console A's redacted frames
   (2026-12-05, images/ride, each
   redacted to the probed boxes): the main menu on foot, right after a fly and
   riding, in Scarlet (Traditional Chinese) and Violet (English); the overworld
   on the Blueberry bridge with no menu, and the same spot right after Plus,
   where the game refuses the ride with a dialog ("no ride here"), which
   Dialog_box reads; and from later runs (2026-12-02 to 12-14, both games) the
   menu on foot at night, at dusk, over snow, grass, a village and a city, and
   the overworld with no menu over dusk ground and a green floor; and a menu in
   the map app (scenes/map_app), the nearest wrong strip. Each frame with its colours shifted as another capture
   card might show it (fixtures/ride.shifted.probes.jsonl, regen_fixture.sh),
   named <shift>/<frame>, reads as the frame itself, but for [shifted_misreads]. The strip's headroom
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
    ("scarlet-foot-menu-night", menu On_foot);
    ("scarlet-foot-menu-dusk", menu On_foot);
    ("scarlet-foot-menu-village", menu On_foot);
    ("scarlet-foot-menu-city", menu On_foot);
    ("violet-foot-menu-night", menu On_foot);
    ("violet-foot-menu-snow", menu On_foot);
    ("violet-foot-menu-grass", menu On_foot);
    ("violet-dusk-ground", { travel = None; dialog = No_dialog });
    ("violet-dusk-ground-2", { travel = None; dialog = No_dialog });
    ("violet-green-floor", { travel = None; dialog = No_dialog });
    ("scarlet-bridge-overworld", { travel = None; dialog = No_dialog });
    ("scarlet-mount-refused", { travel = None; dialog = Finished });
    ("clear-destination-zh-Hant", { travel = None; dialog = No_dialog });
  ]

(* A known defect: the map app menu's strip, darkened, is an on-foot strip's in
   sum, spread and hue. No limit on them tells the two apart. *)
let shifted_misreads =
  List.map
    (fun shift -> shift ^ "/clear-destination-zh-Hant.jpg")
    [ "bminus12"; "bright90"; "gminus12"; "rminus12" ]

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

let shifted_case (path, probes) =
  if List.mem path shifted_misreads then
    path >:: fun _ ->
    assert_that (reading probes) (equal_to ~printer:show_reading (menu On_foot))
  else case (path, probes)

let strip probes =
  Switch.Solid_color.stats (measurements probes) "sv.ride_indicator"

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

let main_menu_shifted = fixture "main_menu.shifted"
let every_frame = frames @ shifted @ main_menu_shifted

let stats_of frames travel =
  List.filter_map
    (fun (path, probes) ->
      match
        List.assoc_opt (frame_name path) (expected @ main_menu_expected)
      with
      | Some r when r.travel = travel -> strip probes
      | _ -> None)
    frames

let fold f init xs = List.fold_left f init xs

(* On foot: the most the strip's channels and their stddevs sum to (limits 148
   and 15), and the least the channels sum to with no main menu where the
   stddevs pass, as captured and with the shifts, which leave almost no gap;
   riding: the least red, green and red over blue (limits 200,
   200, 40) and the most the stddevs sum to (limit 30). *)
let headroom _ =
  let open Switch.Solid_color in
  let foot = stats_of every_frame (Some On_foot)
  and ride = stats_of every_frame (Some Riding) in
  let flat s = sum s.stddev <= 15. in
  let max_by f = fold (fun a s -> Float.max a (f s)) 0. in
  let min_by f = fold (fun a s -> Float.min a (f s)) Float.infinity in
  let foot_sum = max_by (fun s -> sum s.mean) foot
  and foot_spread = max_by (fun s -> sum s.stddev) foot
  and no_menu_sum frames =
    min_by (fun s -> sum s.mean) (List.filter flat (stats_of frames None))
  and ride_rg = min_by (fun s -> Float.min s.mean.r s.mean.g) ride
  and ride_rb = min_by (fun s -> s.mean.r -. s.mean.b) ride
  and ride_spread = max_by (fun s -> sum s.stddev) ride in
  let captured_sum = no_menu_sum frames
  and shifted_sum = no_menu_sum every_frame in
  Printf.printf
    "ride indicator: on foot sum <= %.1f (limit 148), no main menu >= %.1f as \
     captured and >= %.1f shifted, stddev sum <= %.1f (limit 15); riding \
     red/green >= %.1f (limit 200), red over blue >= %.1f (limit 40), stddev \
     sum <= %.1f (limit 30)\n"
    foot_sum captured_sum shifted_sum foot_spread ride_rg ride_rb ride_spread;
  assert_that foot_sum (lt (module Float_ord) 145.);
  assert_that captured_sum (gt (module Float_ord) 155.);
  assert_that shifted_sum (gt (module Float_ord) foot_sum);
  assert_that foot_spread (lt (module Float_ord) 12.);
  assert_that
    (List.length foot, List.length ride)
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "%d on foot, %d riding" a b)
       (128, 29))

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
         @ List.map case frames
         @ List.map shifted_case shifted)
