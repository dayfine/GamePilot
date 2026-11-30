(* The battle move list on console A's 2026-11-29 Latios run
   battle-catch-testing-13 (images/moves/, redacted to the list's Y badge, PP
   cell bands and PP numbers): Venusaur's list with Synthesis at 0/5 (the
   failure capture, 1920x1080), at 2/5 and at 1/5 (run frames, 640x360
   scaled up), and four screens that must not read as the list (it fading
   in, the action menu with the Fight button's red under row 0, a white sky
   behind the cells, a move's flash); each again with its colours shifted as
   another capture card might show them (fixtures/moves.shifted.probes.jsonl,
   regen_fixture.sh), named <shift>/<image>: each must read as the capture
   itself does, except that the list fading in may read as shown under a
   shift (it is only read once it holds). *)

open OUnit2
open Matchers
open Bdsp_readers

let fixtures = Image_probe_fixtures.read_image_probes "moves.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "moves.shifted.probes.jsonl"

let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }

(* Shown, then each move slot's out-of-PP reading. *)
let reading probes =
  let m = frame probes in
  ( Battle_move_list.shown m,
    List.map (Battle_move_list.out_of_pp m) [ 1; 2; 3; 4 ] )

let show_reading (shown, outs) =
  Printf.sprintf "shown=%b [%s]" shown
    (String.concat "; "
       (List.map
          (function None -> "-" | Some true -> "out" | Some false -> "pp")
          outs))

let image name = List.assoc ("./" ^ name ^ ".png") fixtures

(* "./<shift>/<image>" to "./<image>". *)
let unshifted image =
  match String.split_on_char '/' image with
  | [ "."; _; file ] -> "./" ^ file
  | _ -> failwith ("no shift in " ^ image)

let not_shown = (false, [ None; None; None; None ])
let out_first = (true, [ Some true; Some false; Some false; Some false ])
let all_pp = (true, [ Some false; Some false; Some false; Some false ])

let case name input expected =
  name >:: fun _ ->
  assert_that (reading (image input)) (equal_to ~printer:show_reading expected)

let fading_in = "./list-fading-in.png"

let shifted_case (image, probes) =
  let expected = reading (List.assoc (unshifted image) fixtures) in
  "shifted: " ^ image >:: fun _ ->
  let actual = reading probes in
  if unshifted image = fading_in && fst actual then
    assert_that actual (equal_to ~printer:show_reading all_pp)
  else assert_that actual (equal_to ~printer:show_reading expected)

let () =
  run_test_tt_main
    ("move_list_captures"
    >::: [
           case "Synthesis at 0/5: move 1 is out" "pp-zero-synthesis" out_first;
           case "Synthesis at 2/5 (yellow)" "pp-two-synthesis" all_pp;
           case "Synthesis at 1/5 (orange)" "pp-one-synthesis" all_pp;
           case "the list fading in" "list-fading-in" not_shown;
           case "the action menu, Fight's red under row 0" "action-menu-fight"
             not_shown;
           case "a white sky behind the cells" "sky-behind-cells" not_shown;
           case "a move's flash" "move-flash" not_shown;
         ]
         @ List.map shifted_case shifted)
