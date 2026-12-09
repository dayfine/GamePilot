(* Sv_readers.Wild_ball_button on console A's 1080p frames (images/wild-ball,
   2026-12-01 to 12-09, regen_fixture.sh): the twelve wild
   battles' action menus (wild-*: Scarlet in Traditional Chinese and Violet in
   English, day, dusk and night, over grass, forest, rock, sand and the
   player's own Pokémon) show the X, and so does each with its colours shifted
   as another capture card might show it
   (fixtures/wild-ball.shifted.probes.jsonl). Fourteen others do not: a
   trainer's, Katy's, two Titans' and the academy's double battle menus, move
   lists in a wild and a Team Star battle, a move's effect in Nemona's battle,
   the Bag, an evolution, three overworlds and a dialog.

   Headroom, shifts included (printed): wild menus score 0.006 at most, the
   others 0.12 at least, against the limit 0.03.

   Fakes: [at] builds the daemon's template-match result for the X's search. *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let wild name = String.starts_with ~prefix:"wild-" name
let frames = fixture "fixtures/wild-ball.probes.jsonl"
let shifted = fixture "fixtures/wild-ball.shifted.probes.jsonl"

let frame_case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Wild_ball_button.shown (measurements probes))
    (equal_to ~printer:string_of_bool (wild (frame_name path)))

let counts _ =
  let wild_count =
    List.length (List.filter (fun (p, _) -> wild (frame_name p)) frames)
  in
  assert_that
    (wild_count, List.length frames - wild_count)
    (equal_to
       ~printer:(fun (w, o) -> Printf.sprintf "%d wild, %d other" w o)
       (12, 14));
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length frames))

let score probes =
  match List.assoc_opt "sv.wild_ball_button" probes with
  | Some (Wire.Template_match { score; _ }) -> score
  | _ -> Float.nan

(* The worst wild score and the best other score, shifts included, printed
   against the limit. *)
let headroom _ =
  let scored =
    List.map
      (fun (p, probes) -> (wild (frame_name p), score probes))
      (frames @ shifted)
  in
  let worst_wild =
    List.fold_left (fun a (w, s) -> if w then Float.max a s else a) 0. scored
  and best_other =
    List.fold_left
      (fun a (w, s) -> if w then a else Float.min a s)
      Float.infinity scored
  in
  Printf.printf
    "headroom wild ball X (limit 0.03): worst wild %.4f, best other %.4f\n"
    worst_wild best_other;
  assert_that (worst_wild < 0.03 && best_other > 0.03) (equal_to true)

let at score : Effects.measurements =
  measurements
    [
      ("sv.wild_ball_button", Wire.Template_match { score; x = 0.49; y = 0.86 });
    ]

let limit _ =
  assert_that (Wild_ball_button.shown (at 0.03)) (equal_to true);
  assert_that (Wild_ball_button.shown (at 0.031)) (equal_to false)

let missing_probe _ =
  assert_that (Wild_ball_button.shown (measurements [])) (equal_to false)

let probes_one _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (List.length (Wild_ball_button.probes ~picture ~template:"t"))
    (equal_to ~printer:string_of_int 1)

let () =
  run_test_tt_main
    ("Sv_readers.Wild_ball_button"
    >::: [
           "12 wild frames, 14 others, every shift" >:: counts;
           "headroom" >:: headroom;
           "0.03 is the limit" >:: limit;
           "a missing probe shows nothing" >:: missing_probe;
           "one probe" >:: probes_one;
         ]
         @ List.map frame_case frames
         @ List.map frame_case shifted)
