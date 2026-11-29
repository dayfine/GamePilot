(* The battle action menu cursor and the Bag's medicine recipient prompt on
   console A's captures (images/battle/, 2026-11-27 Kyogre runs and the
   2026-11-29 Latios run's failure.png, redacted to the probed boxes), and on each capture with its colors shifted as another
   capture card might show them (fixtures/battle.shifted.probes.jsonl,
   regen_fixture.sh: brightness times 0.9 and 1.1, one channel plus or minus
   12, 10% toward mid-grey), named <shift>/<image>: each must read as the
   capture itself does.

   The captures hold the cursor on Fight, and on Run with a cloudy white sky
   behind the menu (where white corners misread the cursor,
   test_battle_cursor_wire_log); rows 1 and 2 are the same corners one row
   height lower, covered by the synthetic frames in test_battle_catch_steps.

   TODO(test): console captures with the cursor on Pokémon and Bag, a
   capture right after a switch-in and after a breakout (the menu's opening
   row then), and one per game language. NOTE: every capture so far is
   Traditional Chinese on console A's capture card. *)

open Bdsp_readers

let fixtures = Image_probe_fixtures.read_image_probes "battle.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "battle.shifted.probes.jsonl"

let text probes =
  let m : Wire.frame = { seq = 1; t_ms = 0.; probes } in
  let row =
    match Battle_hud.action_menu_row m with
    | Some row -> Printf.sprintf "cursor on row %d" row
    | None -> "no cursor row"
  in
  if Bag_pocket_reader.medicine_target_shown m then
    row ^ ", the medicine prompt"
  else row

let read name () = text (List.assoc ("./" ^ name ^ ".png") fixtures)

(* "./<shift>/<image>" to "./<image>". *)
let unshifted image =
  match String.split_on_char '/' image with
  | [ "."; _; file ] -> "./" ^ file
  | _ -> failwith ("no shift in " ^ image)

let shifted_cases =
  List.map
    (fun (image, probes) : Table_test.case ->
      {
        name = "shifted: " ^ image;
        input = (fun () -> text probes);
        expectation = text (List.assoc (unshifted image) fixtures);
      })
    shifted

let case name input expectation : Table_test.case =
  { name; input = read input; expectation }

let () =
  Table_test.run "battle_captures"
    ([
       case "Fight highlighted over Kyogre" "menu-fight-kyogre"
         "cursor on row 0";
       case "Fight highlighted over the trainer" "menu-fight-trainer"
         "cursor on row 0";
       case "Fight highlighted over a shiny Kyogre" "menu-fight-shiny"
         "cursor on row 0";
       case "Run highlighted under a cloudy white sky" "menu-run-cloud-sky"
         "cursor on row 3";
       case "menu still sliding in: no corners on the left" "menu-sliding-in"
         "no cursor row";
       case "X ball carousel: not the action menu" "ball-carousel"
         "no cursor row";
       case "medicine recipient prompt" "medicine-target-prompt"
         "no cursor row, the medicine prompt";
     ]
    @ shifted_cases)
