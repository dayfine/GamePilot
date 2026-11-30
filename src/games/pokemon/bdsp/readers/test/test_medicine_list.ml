(* The in-battle Medicine list on console A's frames of the 2026-11-29 Latios
   run battle-catch-testing-10 (images/medicine/, redacted to the outline
   strips and icon windows): the list at the top with its cursor on Hyper
   Potion and on Full Restore, scrolled with its cursor on Antidote (the
   second heal's frame: the Bag remembered Full Restore and five Downs went
   past it), on Awakening, under the Use menu on Paralyze Heal and on a PP item
   (the third heal's), and sliding in; each again with its colors shifted as
   another capture card might show them (fixtures/medicine.shifted.probes.jsonl,
   regen_fixture.sh), named <shift>/<image>: each must read as the capture
   itself does.

   And console A's 1080p captures (2026-11-30): the cursor moved down one row
   at a time from Potion at the top to Paralyze Heal (the list scrolling from
   the sixth Down, the cursor held on row 5), the failure capture of
   battle-catch-testing-1 (scrolled to Antidote .. PP Up, the cursor on
   Paralyze Heal), and that run's frame 150, the cursor on Full Restore (row
   1) while the catcher, its first templates scoring Full Restore 0.0112
   against a limit of 0.010, found no Full Restore. *)

open OUnit2
open Matchers
open Bdsp_readers

let fixtures = Image_probe_fixtures.read_image_probes "medicine.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "medicine.shifted.probes.jsonl"

let full_restore = "Full Restore"
let max_potion = "Max Potion"
let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let read probes name = Medicine_list.read (frame probes) name
let image name = List.assoc ("./" ^ name ^ ".png") fixtures

let show = function
  | None -> "None"
  | Some (v : Medicine_list.view) ->
      Printf.sprintf "cursor %d, item %s" v.cursor
        (Option.fold ~none:"none" ~some:string_of_int v.item)

let view cursor item = Some { Medicine_list.cursor; item }

let case input name expected =
  Printf.sprintf "%s: %s" input name >:: fun _ ->
  assert_that (read (image input) name) (equal_to ~printer:show expected)

(* "./<shift>/<image>" to "./<image>". *)
let unshifted image =
  match String.split_on_char '/' image with
  | [ "."; _; file ] -> "./" ^ file
  | _ -> failwith ("no shift in " ^ image)

let shifted_cases (image, probes) =
  List.map
    (fun name ->
      let expected = read (List.assoc (unshifted image) fixtures) name in
      Printf.sprintf "shifted: %s: %s" image name >:: fun _ ->
      assert_that (read probes name) (equal_to ~printer:show expected))
    [ full_restore; max_potion ]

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

(* The 1080p captures, the cursor moved down [k] rows from the top: the row
   it shows on, and Full Restore's and Max Potion's rows. *)
let console_down =
  [
    ("console-down0-potion", 0, Some 5, Some 4);
    ("console-down1-fresh-water", 1, Some 5, Some 4);
    ("console-down2-super-potion", 2, Some 5, Some 4);
    ("console-down3-hyper-potion", 3, Some 5, Some 4);
    ("console-down4-max-potion", 4, Some 5, Some 4);
    ("console-down5-full-restore", 5, Some 5, Some 4);
    ("console-down6-revive", 5, Some 4, Some 3);
    ("console-down7-max-revive", 5, Some 3, Some 2);
    ("console-down8-moomoo-milk", 5, Some 2, Some 1);
    ("console-down9-antidote", 5, Some 1, Some 0);
    ("console-down10-paralyze-heal", 5, Some 0, None);
  ]

let console_cases (input, cursor, restore, potion) =
  [
    case input full_restore (view cursor restore);
    case input max_potion (view cursor potion);
  ]

let () =
  run_test_tt_main
    ("medicine_list"
    >::: [
           case "list-hyper-potion" full_restore (view 3 (Some 5));
           case "list-hyper-potion" max_potion (view 3 (Some 4));
           case "list-full-restore" full_restore (view 5 (Some 5));
           case "list-full-restore" max_potion (view 5 (Some 4));
           case "list-antidote-scrolled" full_restore (view 5 (Some 1));
           case "list-antidote-scrolled" max_potion (view 5 (Some 0));
           case "list-awakening" full_restore (view 5 None);
           case "list-awakening" max_potion (view 5 None);
           case "use-paralyze-heal" full_restore (view 5 (Some 0));
           case "use-paralyze-heal" max_potion (view 5 None);
           case "use-pp-item" full_restore (view 5 None);
           case "use-pp-item" max_potion (view 5 None);
           case "list-sliding-in" full_restore None;
           case "testing1-150-full-restore" full_restore (view 1 (Some 1));
           case "testing1-150-full-restore" max_potion (view 1 (Some 0));
           case "console-failure-paralyze-heal" full_restore (view 1 None);
           case "console-failure-paralyze-heal" max_potion (view 1 None);
         ]
         @ List.concat_map console_cases console_down
         @ List.map asset_case Medicine_list.icon_assets
         @ List.concat_map shifted_cases shifted)
