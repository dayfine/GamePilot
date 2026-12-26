(* Upstairs_column on console A and B frames of 2026-12-20, taken on a Pokemon
   Center's 2F while walking to the Direct Corner (Cerulean on A, Four Island
   on B): xNN-* stand on map x = NN (checked by talking: the Direct Corner
   attendant answers on x10-*, and one tap from x09-* and x11-* reached it),
   on row 4 below the counter or, *-row5, a row lower; *-talk shows the
   attendant's text box, *-below-trade-door the player just out of the Trade
   Center; none-* are outdoors at a Center's door, the
   battle-record screen and the Trade Center (blue steps against the black),
   where no column reads. The 640x360 none-trade-room-* are the Trade
   Center as each player leaves it after a trade. The fixtures are
   probe_images output (regen_fixtures.sh upstairs_column); the shifted ones
   hold every frame at brightness x0.9 and x1.1, each channel +-12 and in
   grey 10 levels (dev/reader_fixtures/shift_frame.py). The test prints the
   headroom of the color thresholds. *)

open OUnit2
open Matchers
open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let base image = Filename.remove_extension (Filename.basename image)

(* The x a frame's name gives: xNN-..., or none. *)
let expected image =
  let name = base image in
  if String.length name > 3 && name.[0] = 'x' then
    int_of_string_opt (String.sub name 1 2)
  else None

let printer = function None -> "none" | Some x -> string_of_int x

let frame_case label (image, probes) =
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  assert_that
    (Upstairs_column.player_x (measurements probes))
    (equal_to ~printer (expected image))

let trade_room image =
  String.starts_with ~prefix:"none-trade-room-" (base image)

(* Blue over red of a frame's boxes that are not the black, left to right. *)
let blue_over_red (_, probes) =
  List.filter_map
    (fun c ->
      match
        Solid_color.read (measurements probes) (Upstairs_column.column_id c)
      with
      | Some s when Solid_color.sum s.mean > Upstairs_column.dark_max_sum ->
          Some (s.mean.b -. s.mean.r)
      | Some _ | None -> None)
    Upstairs_column.columns

(* Every box upstairs is the room's; in the trade room the one next to the
   black must not pass for it. *)
let headroom label images =
  let on keep = List.filter (fun (image, _) -> keep image) images in
  let floor, wall =
    on (fun i -> Option.is_some (expected i))
    |> List.concat_map blue_over_red
    |> List.partition (fun d -> d < 0.)
  in
  let edges =
    on trade_room
    |> List.filter_map (fun frame ->
           List.nth_opt (List.rev (blue_over_red frame)) 0)
  in
  Printf.printf
    "headroom upstairs column, %s: floor red over blue at least %.0f (limit \
     %.0f); wall blue over red at least %.0f (limit %.0f), the trade room's \
     last box at most %.0f\n"
    label
    (-.List.fold_left max (-255.) floor)
    Upstairs_column.floor_min_red_over_blue
    (List.fold_left min 255. wall)
    Upstairs_column.wall_min_blue_over_red
    (List.fold_left max (-255.) edges)

let read path = Image_probe_fixtures.read_image_probes path

let () =
  let switch = read "fixtures/upstairs_column.switch.probes.jsonl" in
  let shifted = read "fixtures/upstairs_column.switch.shifted.probes.jsonl" in
  headroom "real" switch;
  headroom "shifted" shifted;
  run_test_tt_main
    ("Upstairs column"
    >::: List.map (frame_case "switch") switch
         @ List.map (frame_case "switch shifted") shifted
         @ [
             ( "missing probes" >:: fun _ ->
               assert_that
                 (Upstairs_column.player_x (measurements []))
                 (equal_to ~printer None) );
           ])
