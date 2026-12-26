(* Relearner_list on console captures of one visit to the Move Maniac on Two
   Island, from his offer to the mushrooms handed over: list-row<n> with the
   arrow on row n, also behind the screen's questions and pages; room-* and
   party, where no list shows; and forget-row2, the known moves to give one up
   from, which the action reads next. other-* are other screens with boxes,
   lists and texts, read as no list. The fixtures are probe_images output
   (regen_fixtures.sh relearner); the shifted ones hold every frame in
   shift_frame.py's nine colour shifts. The test prints the panel's shares. *)

open OUnit2
open Matchers
open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let base image = Filename.remove_extension (Filename.basename image)

let row_in_name ~prefix image =
  if String.starts_with ~prefix (base image) then
    let at = String.length prefix in
    Some (int_of_string (String.sub (base image) at 1))
  else None

let row_text = function Some r -> string_of_int r | None -> "none"
let is_row = equal_to ~printer:row_text

let frame_case label (image, probes) =
  let m = measurements probes in
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  assert_that (Relearner_list.row m)
    (is_row (row_in_name ~prefix:"list-row" image))

(* The forget list as Frlg_battle.Level_up_screens knows it. *)
let forget_case label (image, probes) =
  let m = measurements probes in
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  let forget = row_in_name ~prefix:"forget-row" image in
  assert_that
    (Summary_screen.page m <> None)
    (equal_to ~printer:string_of_bool (forget <> None));
  if forget <> None then assert_that (Move_list_cursor.row m) (is_row forget)

let headroom images =
  let shares on =
    List.filter_map
      (fun (image, probes) ->
        if row_in_name ~prefix:"list-row" image <> None = on then
          Color_count.share (measurements probes) Relearner_list.panel_id
        else None)
      images
  in
  Printf.printf
    "headroom relearner list: panel share at least %.2f on the list, at most \
     %.2f elsewhere (limit %.2f)\n"
    (List.fold_left min 1. (shares true))
    (List.fold_left max 0. (shares false))
    Relearner_list.min_panel_share

let read = Image_probe_fixtures.read_image_probes

let () =
  let switch = read "fixtures/relearner.switch.probes.jsonl" in
  let shifted = read "fixtures/relearner.switch.shifted.probes.jsonl" in
  headroom switch;
  headroom shifted;
  let cases label images =
    List.map (frame_case label) images @ List.map (forget_case label) images
  in
  run_test_tt_main
    ("relearner list"
    >::: cases "switch" switch
         @ cases "switch shifted" shifted
         @ [
             ( "no probes: no list" >:: fun _ ->
               assert_that (Relearner_list.row (measurements [])) (is_row None)
             );
           ])
