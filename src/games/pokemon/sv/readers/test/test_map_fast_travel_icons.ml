(* Map_fast_travel_icons on frames of the map (images/fast-travel-icons): two
   1080p failure frames of 05.19's fly to East Province (Area Three)
   Watchtower, the cursor short of its icon and A's menu open, with Levincia's
   registered Center (its wing badge) in view; a 640-wide frame of the map
   opened in Orthworm's arena with the watchtower's icon; and a 640-wide frame
   with a registered Center's badge and no fast-travel icon. Each frame's icons
   are listed: those every read must find, and those a blurred 640-wide frame
   may lose; the read keeps only icons away from the Centers it reads. Shifted
   as another capture card might show them
   (fixtures/fast-travel-icons.shifted.probes.jsonl, named <shift>/<frame>),
   the 1080p frames read the same; the 640-wide ones may lose an icon but read
   nothing else. *)

open OUnit2
open Matchers
open Sv_readers

type icon = Map_fast_travel_icons.icon = { x : float; y : float }

let read (probes : (string * Wire.probe_result) list) =
  Map_fast_travel_icons.read_away_from_centres { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

type icons = { must : (float * float) list; may : (float * float) list }

let expected =
  [
    ("short-west-menu", { must = [ (894., 571.) ]; may = [] });
    ("short-north-menu", { must = [ (924., 601.) ]; may = [] });
    ("arena-small", { must = []; may = [ (656., 720.) ] });
    ("center-wing-small", { must = []; may = [] });
  ]

let full_size = [ "short-west-menu"; "short-north-menu" ]

(* A read centre this close to a listed one is that icon. *)
let near_px = 6.

let near (ex, ey) { x; y } =
  Float.abs (x -. ex) <= near_px && Float.abs (y -. ey) <= near_px

let show_icons icons =
  String.concat " "
    (List.map (fun i -> Printf.sprintf "(%.0f, %.0f)" i.x i.y) icons)

let frames = fixture "fast-travel-icons"
let shifted = fixture "fast-travel-icons.shifted"
let shifts = 9

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let assert_reads ~lossy path probes =
  let icons = read probes in
  let { must; may } = List.assoc (frame_name path) expected in
  let found c = List.exists (near c) icons in
  let listed i = List.exists (fun c -> near c i) (must @ may) in
  let wanted = if lossy then [] else must in
  List.iter
    (fun c ->
      assert_bool
        (Printf.sprintf "no icon at (%.0f, %.0f): %s" (fst c) (snd c)
           (show_icons icons))
        (found c))
    wanted;
  List.iter
    (fun i ->
      assert_bool
        (Printf.sprintf "an icon at (%.0f, %.0f) is no fast-travel icon" i.x i.y)
        (listed i))
    icons

let case (path, probes) =
  path >:: fun _ -> assert_reads ~lossy:false path probes

let shifted_case (path, probes) =
  let lossy = not (List.mem (frame_name path) full_size) in
  path >:: fun _ -> assert_reads ~lossy path probes

(* Without the Centers, the badge by Levincia's Center reads as an icon: what
   away_from_centres is for. *)
let badge_without_centres _ =
  let _, probes =
    List.find (fun (p, _) -> frame_name p = "short-west-menu") frames
  in
  let all = Map_fast_travel_icons.read { seq = 1; t_ms = 0.; probes } in
  assert_bool
    (Printf.sprintf "no badge read: %s" (show_icons all))
    (List.exists (near (1350., 824.)) all)

let () =
  run_test_tt_main
    ("SV map fast-travel icons"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "a Center's badge reads without the Centers"
           >:: badge_without_centres;
         ]
         @ List.map case frames
         @ List.map shifted_case shifted)
