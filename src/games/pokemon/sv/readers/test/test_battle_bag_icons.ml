(* Battle_bag_icons on the Bag's rows (images/battle-bag-icons, each redacted
   to the icon cells): Scarlet's battle Bag in 05.21's runs of 2026-12-09
   (Traditional Chinese; Super Potion lit, Revive, Full Heal, Ether; then, the
   potions spent, Revive lit, Full Heal, Ether), Violet's Bag in English on
   the overworld (Potion lit, Super Potion, Revive, Ether; a 1080p capture and
   a 640-wide frame). Each frame again
   with its colours shifted one way (shift_frame.py --one, named
   <shift>/<frame>) reads the same. The distances' headroom against the
   reader's limits is printed. *)

open OUnit2
open Matchers
open Sv_readers
module I = Battle_bag_icons

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let icons =
  let path = "../../assets/battle-bag/item-icons.json" in
  match I.of_json (Yojson.Safe.from_file path) with
  | Ok t -> t
  | Error e -> failwith e

let scarlet_full =
  [ Some I.Super_potion; Some Revive; Some Full_heal; Some Ether ]

let violet = [ Some I.Potion; Some Super_potion; Some Revive; Some Ether ]

(* Rows 0 to 5 of each frame; the rows past its items hold none. *)
let rows items =
  items @ List.init (Battle_bag.rows - List.length items) (fun _ -> None)

let expected : (string * I.item option list) list =
  [
    ("scarlet-full-row0", rows scarlet_full);
    ("scarlet-full-row0-b", rows scarlet_full);
    ( "scarlet-no-potions-row0",
      rows [ Some I.Revive; Some Full_heal; Some Ether ] );
    ("violet-overworld-1080", rows violet);
    ("violet-overworld", rows violet);
  ]

let show = function None -> "no item" | Some i -> I.item_name i
let frames = fixture "battle-bag-icons" @ fixture "battle-bag-icons.shifted"

let labelled =
  List.filter_map
    (fun (path, probes) ->
      Option.map
        (fun e -> (path, e, measurements probes))
        (List.assoc_opt (frame_name path) expected))
    frames

let case (path, items, m) =
  path >:: fun _ ->
  assert_that
    (List.map show (List.init Battle_bag.rows (I.read_row icons m)))
    (equal_to ~printer:(String.concat ", ") (List.map show items))

let distance_of m r item = List.assoc_opt item (I.distances icons m r)

(* The right item's distance, at most; any other item's (or any item's on a
   row with none), at least. *)
let headroom _ =
  let right = ref 0. and wrong = ref Float.infinity in
  List.iter
    (fun (_, items, m) ->
      List.iteri
        (fun r want ->
          List.iter
            (fun item ->
              match distance_of m r item with
              | Some d when Some item = want -> right := Float.max !right d
              | Some d -> wrong := Float.min !wrong d
              | None -> ())
            (I.items icons))
        items)
    labelled;
  Printf.printf
    "battle bag icons: the right item <= %.1f, another >= %.1f (limit %.0f, \
     margin %.0f)\n"
    !right !wrong I.max_distance I.min_margin;
  assert_that (List.length labelled)
    (equal_to ~printer:string_of_int (2 * List.length expected))

let () =
  run_test_tt_main
    ("SV battle bag icons"
    >::: [ "headroom" >:: headroom ] @ List.map case labelled)
