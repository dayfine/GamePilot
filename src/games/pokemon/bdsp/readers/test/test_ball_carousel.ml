(* The X-button ball carousel on console A's 1920x1080 captures of 2026-11-30
   (a Latios battle, images/balls/, redacted to the two strips and the icon
   window): the carousel on each of the Bag's ten balls, each again with its
   colors shifted as another capture card might show it
   (fixtures/balls.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<image>: each must read as its ball, and as an unknown ball with its
   own template left out (a Master Ball, which has none, reads so). *)

open OUnit2
open Matchers
open Bdsp_readers

let fixtures = Image_probe_fixtures.read_image_probes "balls.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "balls.shifted.probes.jsonl"

let names = List.map fst Ball_carousel.icon_assets
let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let read probes names = Ball_carousel.read (frame probes) names

let show = function
  | None -> "None"
  | Some (Ball_carousel.Ball name) -> name
  | Some Ball_carousel.Unknown_ball -> "unknown ball"

(* Each capture, "./carousel-<slug>.png", and the ball it shows. *)
let captures =
  [
    ("poke", "Poké Ball");
    ("premier", "Premier Ball");
    ("great", "Great Ball");
    ("dusk", "Dusk Ball");
    ("quick", "Quick Ball");
    ("dive", "Dive Ball");
    ("nest", "Nest Ball");
    ("net", "Net Ball");
    ("ultra", "Ultra Ball");
    ("luxury", "Luxury Ball");
  ]

let image_ball image =
  let file = Filename.chop_suffix (Filename.basename image) ".png" in
  let prefix = String.length "carousel-" in
  let slug = String.sub file prefix (String.length file - prefix) in
  List.assoc slug captures

let cases (image, probes) =
  let ball = image_ball image in
  let others = List.filter (( <> ) ball) names in
  [
    ( image >:: fun _ ->
      assert_that (read probes names)
        (equal_to ~printer:show (Some (Ball_carousel.Ball ball))) );
    ( image ^ " without its own template" >:: fun _ ->
      assert_that (read probes others)
        (equal_to ~printer:show (Some Ball_carousel.Unknown_ball)) );
  ]

let not_up _ =
  assert_that (read [] names) (equal_to ~printer:show None);
  let probes = List.assoc "./carousel-ultra.png" fixtures in
  let covered =
    ("bdsp_ball_count_box", Wire.Color_count { fraction = 0.3; mean = None })
    :: List.remove_assoc "bdsp_ball_count_box" probes
  in
  assert_that (read covered names) (equal_to ~printer:show None)

let every_capture _ =
  assert_that (List.length fixtures)
    (equal_to ~printer:string_of_int (List.length captures))

(* Every template the series runner reads is in the repo (a dune dep here,
   at its path under src/). *)
let asset_case (name, path) =
  "asset: " ^ name >:: fun _ ->
  let prefix = "src/" in
  let local =
    String.sub path (String.length prefix)
      (String.length path - String.length prefix)
  in
  let from_test = Filename.concat "../../../../.." local in
  assert_bool (path ^ " missing") (Sys.file_exists from_test)

let () =
  run_test_tt_main
    ("ball_carousel"
    >::: [ "every capture" >:: every_capture; "not up" >:: not_up ]
         @ List.concat_map cases fixtures
         @ List.concat_map cases shifted
         @ List.map asset_case Ball_carousel.icon_assets)
