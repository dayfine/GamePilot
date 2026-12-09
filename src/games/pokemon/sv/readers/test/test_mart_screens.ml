(* Sv_readers.Mart_screens on console A's Violet at the Area Three Pokécenter's
   Mart (images/mart, 2026-12-09, regen_fixture.sh): five buying lists
   (list-row<N>*: the cursor on rows 0, 1 and 9, the quantity box, the price
   line with its pay prompt) read their row, the clerk's menu
   (clerk-menu-on-buy) reads on "I'd like to buy", and six others read
   neither: the overworld at the counter, the clerk's two dialogs, the map, a
   Star barrage and its bell's Yes/No prompt (upscaled). Each again with its
   colours shifted (fixtures/mart.shifted.probes.jsonl). *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let frames = fixture "fixtures/mart.probes.jsonl"
let shifted = fixture "fixtures/mart.shifted.probes.jsonl"

(* list-row<N>... -> Some N. *)
let expected_row name =
  let prefix = "list-row" in
  if String.starts_with ~prefix name then
    let digit = String.sub name (String.length prefix) 1 in
    int_of_string_opt digit
  else None

let row_case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Mart_screens.list_row (measurements probes))
    (equal_to
       ~printer:(function None -> "none" | Some r -> string_of_int r)
       (expected_row (frame_name path)))

let clerk_case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Mart_screens.clerk_on_buy (measurements probes))
    (equal_to ~printer:string_of_bool
       (String.starts_with ~prefix:"clerk-menu" (frame_name path)))

let counts _ =
  let lists =
    List.length
      (List.filter (fun (p, _) -> expected_row (frame_name p) <> None) frames)
  in
  assert_that
    (lists, List.length frames)
    (equal_to
       ~printer:(fun (l, n) -> Printf.sprintf "%d lists of %d" l n)
       (5, 12));
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length frames))

let missing _ =
  assert_that (Mart_screens.list_row (measurements [])) (equal_to None);
  assert_that (Mart_screens.clerk_on_buy (measurements [])) (equal_to false)

let probes_count _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (List.length (Mart_screens.probes ~picture))
    (equal_to ~printer:string_of_int (4 + Mart_screens.list_rows))

let () =
  run_test_tt_main
    ("Sv_readers.Mart_screens"
    >::: [
           "5 lists of 12 frames, every shift" >:: counts;
           "missing probes read nothing" >:: missing;
           "fourteen probes" >:: probes_count;
         ]
         @ List.map row_case (frames @ shifted)
         @ List.map clerk_case (frames @ shifted))
