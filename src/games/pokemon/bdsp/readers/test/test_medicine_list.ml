(* The in-battle Medicine list on console A's frames of the 2026-11-29 Latios
   run battle-catch-testing-10 (images/medicine/, redacted to the outline
   strips and icon windows): the list at the top with its cursor on Hyper
   Potion and on Full Restore, scrolled with its cursor on Antidote (the
   second heal's frame: the Bag remembered Full Restore and five Downs went
   past it), on Awakening, under the Use menu on Paralyze Heal and on a PP item
   (the third heal's), and sliding in; each again with its colors shifted as
   another capture card might show them (fixtures/medicine.shifted.probes.jsonl,
   regen_fixture.sh), named <shift>/<image>: each must read as the capture
   itself does. *)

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
         ]
         @ List.map asset_case Medicine_list.icon_assets
         @ List.concat_map shifted_cases shifted)
