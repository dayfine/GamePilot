(* Sv_readers.Talk_menu on two consoles' talks (regen_fixture.sh): console A's
   Scarlet in Traditional Chinese at the Glaseado Gym test's staff after a lost
   Snow Slope Run (images/talk-menu, 2026-12-11): the staff's menu with its
   cursor on the top row (menu-on-top-row) reads, and five others do not: the
   post-run talk's three lines (one mid-fade), the overworld beside the staff
   and the question before the menu. And console A's Violet at a Poké Mart
   (images/mart, 2026-12-09, Mart_screens' frames): the clerk's menu on "I'd
   like to buy" and the list's pay prompt, which lights the same rows, read;
   the other ten do not. Each again with its colours shifted
   (fixtures/*.shifted.probes.jsonl). Headroom, shifts included, is printed:
   the top row's weakest yes against its strongest no, and the row below's
   darkest channel on a yes. *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let talks = fixture "fixtures/talk-menu.probes.jsonl"
let talks_shifted = fixture "fixtures/talk-menu.shifted.probes.jsonl"
let marts = fixture "fixtures/mart.probes.jsonl"
let marts_shifted = fixture "fixtures/mart.shifted.probes.jsonl"
let all = talks @ talks_shifted @ marts @ marts_shifted

let on_top_row name =
  List.mem name
    [ "menu-on-top-row"; "clerk-menu-on-buy"; "list-row1-pay-prompt" ]

let is_yes (path, _) = on_top_row (frame_name path)
let is_no frame = not (is_yes frame)

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Talk_menu.on_top_row (measurements probes))
    (equal_to ~printer:string_of_bool (on_top_row (frame_name path)))

let counts _ =
  let yes frames = List.length (List.filter is_yes frames) in
  assert_that
    (yes talks, List.length talks, yes marts, List.length marts)
    (equal_to
       ~printer:(fun (a, b, c, d) ->
         Printf.sprintf "%d menus of %d talk frames, %d of %d mart frames" a b c
           d)
       (1, 6, 2, 12));
  assert_that
    (List.length talks_shifted, List.length marts_shifted)
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "%d, %d" a b)
       (9 * List.length talks, 9 * List.length marts))

let stats probes id = Switch.Solid_color.stats (measurements probes) id
let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev

(* How far a strip is from Menu_colors.yellow (red 200 up, green 150 to 250,
   blue 80 at most): 0 when it passes; 999 when its spread is over 30. *)
let yellow_gap (s : Switch.Solid_color.stats) =
  if spread s > 30. then 999.
  else
    Float.max 0. (200. -. s.mean.r)
    +. Float.max 0. (s.mean.g -. 250.)
    +. Float.max 0. (150. -. s.mean.g)
    +. Float.max 0. (s.mean.b -. 80.)

let darkest (s : Switch.Solid_color.stats) =
  Float.min s.mean.r (Float.min s.mean.g s.mean.b)

let values pick id f =
  List.filter_map
    (fun ((_, probes) as frame) ->
      if pick frame then Option.map f (stats probes id) else None)
    all

let most = List.fold_left Float.max Float.neg_infinity
let least = List.fold_left Float.min Float.infinity

(* A no frame with its top row yellow must fail on the row below: the gap
   printed for those is the row's darkest channel, against the limit 200. *)
let headroom _ =
  let top_yes = values is_yes "sv.talk_menu.top" yellow_gap
  and top_no = values is_no "sv.talk_menu.top" yellow_gap
  and second_yes = values is_yes "sv.talk_menu.second" darkest
  and second_spread = values is_yes "sv.talk_menu.second" spread in
  Printf.printf
    "talk menu: top row yellow gap on menus <= %.0f (0 passes), elsewhere >= \
     %.0f; row below's darkest channel on menus >= %.0f (limit 200), spread <= \
     %.0f (limit 30)\n"
    (most top_yes) (least top_no) (least second_yes) (most second_spread);
  assert_that
    (most top_yes, least top_no > 0., least second_yes >= 200.)
    (equal_to
       ~printer:(fun (a, b, c) -> Printf.sprintf "%.0f, %b, %b" a b c)
       (0., true, true))

let missing _ =
  assert_that (Talk_menu.on_top_row (measurements [])) (equal_to false)

let probes_count _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (List.length (Talk_menu.probes ~picture))
    (equal_to ~printer:string_of_int 2)

let () =
  run_test_tt_main
    ("Sv_readers.Talk_menu"
    >::: [
           "3 menus of 18 frames, every shift" >:: counts;
           "headroom" >:: headroom;
           "missing probes read nothing" >:: missing;
           "two probes" >:: probes_count;
         ]
         @ List.map case all)
