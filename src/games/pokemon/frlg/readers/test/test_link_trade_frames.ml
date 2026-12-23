(* Trade_center, Cable_club and Downstairs_column on console A and B frames of
   2026-12-20, taken through a whole link trade session (see
   link_trade.switch.map): <set>/<expected>__<frame>.png. trade-center/ frames
   expect a Trade_center screen, cable-club/ ones a Cable_club screen (every
   cable-club frame is also not the trade screen), center-1f/ ones a 1F column
   (xNN) or none. The shifted fixture holds every frame at brightness x0.9 and
   x1.1, each channel +-12 and in grey 10 levels. *)

open OUnit2
open Matchers
open Frlg_readers
module TC = Trade_center

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let trade_center_name = function
  | TC.Trade_table None -> "table-none"
  | TC.Trade_table (Some (TC.Slot n)) -> Printf.sprintf "table-slot%d" n
  | TC.Trade_table (Some TC.Cancel) -> "table-cancel"
  | TC.Action_menu -> "action"
  | TC.Confirm -> "confirm"
  | TC.Scene_text -> "scene"
  | TC.Evolution -> "evolution"
  | TC.Dialog_prompt _ -> "dialog"
  | TC.Black_fade -> "fade"
  | TC.Other -> "other"

let cable_club_name = function
  | Cable_club.Desk_menu -> "desk"
  | Group_menu -> "group"
  | Link_screen -> "link"
  | Other -> "other"

let column_name = function None -> "none" | Some x -> Printf.sprintf "x%02d" x

(* The set and the expectation a tagged name gives, after any shift folder. *)
let parse image =
  let parts = String.split_on_char '/' image in
  let set, file =
    match List.rev parts with
    | file :: set :: _ -> (set, file)
    | _ -> ("", image)
  in
  match String.index_opt file '_' with
  | Some i -> (set, String.sub file 0 i)
  | None -> (set, file)

let printer s = s

let frame_case label (image, probes) =
  let m = measurements probes in
  let set, expected = parse image in
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  match set with
  | "trade-center" ->
      assert_that
        (trade_center_name (TC.classify m))
        (equal_to ~printer expected)
  | "cable-club" ->
      assert_that
        (cable_club_name (Cable_club.classify m))
        (equal_to ~printer expected);
      assert_that (TC.trade_table_shows m) (equal_to false)
  | "center-1f" ->
      assert_that
        (column_name (Downstairs_column.player_x m))
        (equal_to ~printer expected)
  | other -> assert_failure ("unknown frame set " ^ other)

let read path = Image_probe_fixtures.read_image_probes path

let () =
  let switch = read "fixtures/link_trade.switch.probes.jsonl" in
  let shifted = read "fixtures/link_trade.switch.shifted.probes.jsonl" in
  run_test_tt_main
    ("Link trade frames"
    >::: List.map (frame_case "switch") switch
         @ List.map (frame_case "switch shifted") shifted
         @ [
             ( "missing probes" >:: fun _ ->
               assert_that
                 (trade_center_name (TC.classify (measurements [])))
                 (equal_to ~printer "other") );
           ])
