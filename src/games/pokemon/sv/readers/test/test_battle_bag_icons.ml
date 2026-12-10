(* Battle_bag_icons on console A's frames (images/battle-bag-icons,
   regen_fixture.sh). Scarlet's battle Bag in Traditional Chinese, 640-wide
   frames of 2026-12-09: all four items with row 0 lit and with the Use box on
   row 2, and the potions spent with row 2 lit. Violet's overworld Bag in
   English, 640 wide, all four items. 1080p captures of both games' overworld
   Bag (2026-12-05): Medicine, and Other Items, where no item reads (its PP Up
   is the nearest to a Potion). Violet's Medicine pocket with an Antidote on
   row 3 (2026-12-09): its battle Bag, 640 wide, with row 0 or 1 lit (the
   latter's icon mid-sway, read as none) and under the Which Pokemon box, and its overworld Bag, 1080p, with row 0 or the
   Antidote lit and after a Center. Each frame again with its colours shifted as
   another capture card might show it (<shift>/<frame>) reads the same; the
   headroom is printed. *)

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

let scarlet_no_potions = [ Some I.Revive; Some Full_heal; Some Ether ]

let violet_medicine =
  [ Some I.Potion; Some Super_potion; Some Revive; Some Antidote; Some Ether ]

(* Rows 0 to 5 of each frame; the rows past its items hold none. *)
let rows items =
  items @ List.init (Battle_bag.rows - List.length items) (fun _ -> None)

let expected : (string * I.item option list) list =
  [
    ("scarlet-battle-full-row0", rows scarlet_full);
    ("scarlet-battle-use-row2", rows scarlet_full);
    ("scarlet-battle-no-potions-row2", rows scarlet_no_potions);
    ("scarlet-overworld-1080", rows [ Some I.Super_potion; Some Revive ]);
    ( "violet-overworld-1080",
      rows [ Some I.Potion; Some Super_potion; Some Revive ] );
    ( "violet-overworld-medicine",
      rows [ Some I.Potion; Some Super_potion; Some Revive; Some Ether ] );
    ("violet-battle-antidote-row0", rows violet_medicine);
    (* Its lit Super Potion is caught mid-sway: none. *)
    ( "violet-battle-antidote-row1",
      rows [ Some I.Potion; None; Some Revive; Some Antidote; Some Ether ] );
    ("violet-battle-antidote-which-pokemon", rows violet_medicine);
    ("violet-medicine-row0-1080", rows violet_medicine);
    ("violet-medicine-antidote-row3-1080", rows violet_medicine);
    ("violet-medicine-center-1080", rows violet_medicine);
    ("scarlet-items-pocket-1080", rows []);
    ("violet-items-pocket-1080", rows []);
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

type headroom = { right : float; wrong : float; margin : float }

(* The right item's distance, at most; any other item's (or any item's on a
   row with none), at least; the right item's lead on the runner-up, least. *)
let row_headroom h m r want =
  match (want, I.distances icons m r) with
  | Some item, (best, d) :: rest when best = item ->
      let margin =
        match rest with (_, next) :: _ -> next -. d | [] -> Float.infinity
      in
      { h with right = Float.max h.right d; margin = Float.min h.margin margin }
  | _, ds ->
      List.fold_left
        (fun h (item, d) ->
          if Some item = want then { h with right = Float.max h.right d }
          else { h with wrong = Float.min h.wrong d })
        h ds

let headroom _ =
  let h =
    List.fold_left
      (fun h (_, items, m) ->
        List.fold_left
          (fun h (r, want) -> row_headroom h m r want)
          h
          (List.mapi (fun r w -> (r, w)) items))
      { right = 0.; wrong = Float.infinity; margin = Float.infinity }
      labelled
  in
  Printf.printf
    "battle bag icons: the right item <= %.1f, another >= %.1f (limit %.0f); \
     lead on the next >= %.1f (margin %.0f)\n"
    h.right h.wrong I.max_distance h.margin I.min_margin;
  assert_that (List.length labelled)
    (equal_to ~printer:string_of_int (List.length frames))

let () =
  run_test_tt_main
    ("SV battle bag icons"
    >::: [ "headroom" >:: headroom ] @ List.map case labelled)
