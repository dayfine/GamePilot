(* Sv_readers.Battle_move_menu.shown_with_pp: a move menu counts only with PP
   digits on slot 2's or slot 3's pill, so an action menu with its cursor on
   Battle, which [read] takes for the move menu on slot 1, is not one.

   Frames: images/battle-move-pp (console A's run frames of 2026-12-03 to
   12-11, each redacted to the menus' boxes; regen_fixture.sh): move menus in
   Scarlet (Traditional Chinese, a court, 1080p) and Violet (English: a plain
   at 1080p with the cursor on a 0-PP move; grass, Iono's stage, Montenevera's
   gym and Ryme's double, 640 wide), the cursor on slots 0 to 2; action menus
   with the cursor on Battle at 1080p (Ryme's double, the 10.03 testing-18
   failure.png; Scarlet's Olive Roll arena, and a Team Star base and a field
   at night, which [read] takes for the move menu on slot 1); and Ryme's
   target screen. Each also with its colours shifted 9 ways
   (fixtures/battle-move-pp.shifted).
   And readings console A's daemon measured in Ryme's double (10.03 testing-4
   to 19, 2026-12-10, fixtures/battle-move-pp-wire, from the wire logs): the
   30 move menus whose pills 2 and 3 are least textured, the 30 action menus
   whose are most. And Scarlet's move menus of 07.04, 09.04 and 09.05
   (fixtures/move-menu-*.wire.jsonl), each frame [read] reads whose pill 2 or
   3 was measured. The weakest move menu's and the strongest other screen's
   pill texture are printed. *)

open OUnit2
open Matchers
open Sv_readers

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frames = fixture "battle-move-pp"
let shifted = fixture "battle-move-pp.shifted"
let wire = fixture "battle-move-pp-wire"

(* Each frame's cursor slot where it shows a move menu. *)
let expected : (string * int option) list =
  [
    ("scarlet-court-moves-slot-0", Some 0);
    ("violet-plain-moves-zero-pp", Some 0);
    ("violet-grass-moves-slot-0", Some 0);
    ("violet-iono-stage-moves-slot-0", Some 0);
    ("violet-montenevera-moves-slot-2", Some 2);
    ("violet-ryme-moves-slot-1", Some 1);
    ("violet-ryme-action-battle", None);
    ("scarlet-olive-roll-action-battle", None);
    ("scarlet-star-base-action-battle", None);
    ("scarlet-night-action-battle", None);
    ("violet-ryme-target", None);
  ]

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let frame_name path = Filename.remove_extension (Filename.basename path)
let shown probes = Battle_move_menu.shown_with_pp (measurements probes)
let slot = function None -> "none" | Some s -> string_of_int s

let case (path, probes) =
  path >:: fun _ ->
  match List.assoc_opt (frame_name path) expected with
  | None -> assert_failure (path ^ ": no expectation")
  | Some want -> assert_that (shown probes) (equal_to ~printer:slot want)

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

(* The action menus [read] mistakes for the move menu on slot 1. *)
let read_as_slot_1 =
  [ "scarlet-star-base-action-battle"; "scarlet-night-action-battle" ]

let test_action_menus_read_as_slot_1 _ =
  List.iter
    (fun (path, probes) ->
      if List.mem (frame_name path) read_as_slot_1 then
        assert_that
          (Battle_move_menu.read (measurements probes))
          (is_some_and (equal_to ~printer:string_of_int 1)))
    frames

let is_move_menu path = String.starts_with ~prefix:"moves/" path

let wire_case (path, probes) =
  path >:: fun _ ->
  let m = measurements probes in
  let want = if is_move_menu path then Battle_move_menu.read m else None in
  if is_move_menu path then
    assert_bool "read as a move menu" (Option.is_some want);
  assert_that (Battle_move_menu.shown_with_pp m) (equal_to ~printer:slot want)

let pill_texture m slot =
  Option.map
    (fun (s : Switch.Solid_color.stats) -> Switch.Solid_color.sum s.stddev)
    (Switch.Solid_color.stats m
       (Printf.sprintf "sv.battle_move_menu.pp.%d" slot))

(* The more textured of pills 2 and 3; [None] if neither was measured. *)
let lower_pills m =
  match List.filter_map (pill_texture m) [ 2; 3 ] with
  | [] -> None
  | l -> Some (List.fold_left Float.max 0. l)

let scarlet_logs =
  [
    "fixtures/move-menu-zero-pp.wire.jsonl";
    "fixtures/move-menu-greyed-busy.wire.jsonl";
  ]

let frame_of_line line : Effects.measurements option =
  match
    Wire.message_of_json
      (Yojson.Safe.Util.member "msg" (Yojson.Safe.from_string line))
  with
  | Ok (Notification (Frame { frame; _ })) -> Some frame
  | _ -> None

(* Scarlet's move menus: the frames [read] reads with pill 2 or 3 measured. *)
let scarlet_menus =
  List.concat_map
    (fun log ->
      In_channel.with_open_text log In_channel.input_lines
      |> List.filter_map frame_of_line
      |> List.filter (fun m ->
             Option.is_some (Battle_move_menu.read m)
             && Option.is_some (lower_pills m)))
    scarlet_logs

let test_scarlet_menus _ =
  assert_bool "some Scarlet frames" (scarlet_menus <> []);
  List.iter
    (fun m ->
      assert_that
        (Battle_move_menu.shown_with_pp m)
        (equal_to ~printer:slot (Battle_move_menu.read m)))
    scarlet_menus

let image_yes (path, _) =
  Option.is_some (Option.join (List.assoc_opt (frame_name path) expected))

let textures sel l =
  List.filter_map
    (fun ((_, probes) as f) ->
      if sel f then lower_pills (measurements probes) else None)
    l

let headroom _ =
  let images = frames @ shifted in
  let yes =
    textures image_yes images
    @ textures (fun (p, _) -> is_move_menu p) wire
    @ List.filter_map lower_pills scarlet_menus
  and no =
    textures (fun f -> not (image_yes f)) images
    @ textures (fun (p, _) -> not (is_move_menu p)) wire
  in
  Printf.printf
    "move menu PP digits (pills 2 and 3, stddev sum): weakest move menu %.1f, \
     strongest other screen %.1f\n"
    (List.fold_left Float.min Float.infinity yes)
    (List.fold_left Float.max 0. no)

let () =
  run_test_tt_main
    ("Sv_readers.Battle_move_menu.shown_with_pp"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "two action menus read as slot 1"
           >:: test_action_menus_read_as_slot_1;
           "Scarlet's move menus (07.04, 09.04, 09.05)" >:: test_scarlet_menus;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted
         @ List.map wire_case wire)
