open OUnit2
open Matchers
open Home_dex_plan
open Home_living_index

(* A stand-in for the real layout: Gengar (94) is shared, Snivy (495) is
   SwSh's own and Sandshrew (27) SV's own; SV also syncs National Dex 906-908
   from odd box 61. So Scarlet wants 27, 94, 906, 907 and 908 (boxes 1, 7 and
   61) and Sword wants 94 and 495 (boxes 7 and 33). *)
let layout : Dex_layout.t =
  let section name species : Dex_layout.section =
    let games = Result.get_ok (Dex_layout.section_games name) in
    { name; boxes = 1; species; games }
  in
  {
    sections =
      [
        section "swsh_sv_overlap" [ 94 ];
        section "swsh_only" [ 495 ];
        section "sv_only" [ 27 ];
      ];
    sv_milestones = [];
    odd_box_sync =
      [
        {
          synced_section = "sv_only";
          first = 906;
          last = 908;
          odd_boxes = [ 61 ];
        };
      ];
  }

let seen box slot outcome : Slot_audit.observation =
  { place = { box; slot }; outcome }

let plan ?(audit = Slot_audit.empty) ?(pass_boxes = 32) game =
  Sync_plan.make layout audit game ~pass_boxes

let home_boxes (plan : Sync_plan.t) =
  List.map (fun (box : Sync_plan.box) -> box.home_box) plan.boxes

let slot_of_national _ =
  assert_that (Living_index.place 906)
    (equal_to { Home_box.box = 61; slot = 6 })

let national_of_slot _ =
  assert_that
    (Living_index.national { box = 61; slot = 6 })
    (equal_to (Some 906))

let even_box_holds_no_species _ =
  assert_that (Living_index.national { box = 62; slot = 6 }) (equal_to None)

let last_box_is_short _ =
  assert_that (List.length (Living_index.slots 69)) (equal_to 5)

let wanted_by_scarlet _ =
  assert_that
    (Sync_plan.wanted layout Scarlet)
    (equal_to [ 27; 94; 906; 907; 908 ])

let wanted_by_sword _ =
  assert_that (Sync_plan.wanted layout Sword) (equal_to [ 94; 495 ])

let unaudited_plans_every_box _ =
  assert_that (home_boxes (plan Scarlet)) (equal_to [ 1; 7; 61 ])

let unaudited_boxes_move_whole _ =
  let moves =
    List.map (fun (box : Sync_plan.box) -> box.move) (plan Scarlet).boxes
  in
  assert_that moves (equal_to Sync_time.[ Whole; Whole; Whole ])

(* Odd boxes are never consecutive: one range each. *)
let odd_boxes_are_single_ranges _ =
  assert_that (plan Scarlet).ranges (equal_to [ [ 1 ]; [ 7 ]; [ 61 ] ])

let passes_take_several_boxes _ =
  assert_that (plan ~pass_boxes:2 Scarlet).passes
    (equal_to [ [ 1; 7 ]; [ 61 ] ])

let one_pass_is_quicker _ =
  let plan = plan Scarlet in
  assert_that (plan.pass_seconds < plan.seconds) (equal_to true)

(* Scarlet synced box 61: 906 moved, 907 marked, 908 refused alone. *)
let box_61_synced =
  Slot_audit.fold Slot_audit.empty Scarlet
    [ seen 61 6 Moved; seen 61 7 Marked; seen 61 8 Refused ]

let read_box_is_not_planned _ =
  assert_that
    (home_boxes (plan ~audit:box_61_synced Scarlet))
    (equal_to [ 1; 7 ])

let moved_counts_as_registered _ =
  assert_that (plan ~audit:box_61_synced Scarlet).registered (equal_to 1)

let stayed_copies_need_overflow _ =
  let needs =
    List.map
      (fun (o : Sync_plan.overflow) -> (o.national, o.why))
      (plan ~audit:box_61_synced Scarlet).overflow
  in
  assert_that needs
    (equal_to [ (907, Slot_audit.Marked); (908, Slot_audit.Refused) ])

let audit_is_per_game _ =
  assert_that
    (home_boxes (plan ~audit:box_61_synced Sword))
    (equal_to [ 7; 33 ])

(* Box 7 under Scarlet: slot 4 (94) unread, slot 2 marked, slot 30 empty. The
   mark splits row 0 in two, and rows 1 to 4 go as a third group. *)
let box_7_with_a_mark =
  let audit =
    Slot_audit.fold Slot_audit.empty Scarlet
      [ seen 7 2 Marked; seen 7 30 Empty ]
  in
  List.find_opt
    (fun (box : Sync_plan.box) -> box.home_box = 7)
    (plan ~audit Scarlet).boxes

let marked_slot_stays _ =
  assert_that
    (Option.map (fun (box : Sync_plan.box) -> box.staying) box_7_with_a_mark)
    (equal_to (Some [ 2 ]))

let box_moves_around_the_mark _ =
  assert_that
    (Option.map (fun (box : Sync_plan.box) -> box.move) box_7_with_a_mark)
    (equal_to (Some (Sync_time.Groups 3)))

let empty_slot_does_not_move _ =
  assert_that
    (Option.map
       (fun (box : Sync_plan.box) -> List.mem 30 box.moving)
       box_7_with_a_mark)
    (equal_to (Some false))

let later_observation_replaces _ =
  let audit = Slot_audit.fold box_61_synced Scarlet [ seen 61 7 Moved ] in
  assert_that
    (Slot_audit.outcome audit Scarlet { box = 61; slot = 7 })
    (equal_to (Some Slot_audit.Moved))

let tsv_round_trip _ =
  let audit = Slot_audit.fold box_61_synced Sword [ seen 61 6 Marked ] in
  let back = Slot_audit_format.of_tsv (Slot_audit_format.to_tsv audit) in
  assert_that
    (Result.map Slot_audit_format.rows back)
    (equal_to (Ok (Slot_audit_format.rows audit)))

let tsv_row_cells _ =
  assert_that
    (Slot_audit_format.rows
       (Slot_audit.fold Slot_audit.empty Violet [ seen 61 6 Moved ]))
    (equal_to [ [ "906"; "61"; "6"; "-"; "moved"; "-"; "-" ] ])

let tsv_needs_its_header _ =
  assert_that
    (Result.is_error (Slot_audit_format.of_tsv "box\tslot\n61\t6\n"))
    (equal_to true)

let observations_json =
  Yojson.Safe.from_string
    {|{"game": "violet",
       "boxes": [{"box": 61, "moved": [6], "marked": [7], "empty": [8]}]}|}

let observations_read _ =
  assert_that
    (Slot_audit_format.observations observations_json)
    (equal_to
       (Ok
          ( Slot_audit.Violet,
            [ seen 61 6 Moved; seen 61 7 Marked; seen 61 8 Empty ] )))

let slot_under_two_outcomes _ =
  let json =
    Yojson.Safe.from_string
      {|{"game": "violet", "boxes": [{"box": 61, "moved": [6], "marked": [6]}]}|}
  in
  assert_that
    (Result.is_error (Slot_audit_format.observations json))
    (equal_to true)

(* A one-box whole range, as box 69's runs of 2026-12-10 (126 and 127 s). *)
let one_whole_box_session _ =
  let seconds = Sync_time.session Sync_time.measured [ [ Whole ] ] in
  assert_that (Float.round seconds) (equal_to 125.)

let () =
  run_test_tt_main
    ("home_living_index"
    >::: [
           "a species' slot" >:: slot_of_national;
           "a slot's species" >:: national_of_slot;
           "an even box holds no species" >:: even_box_holds_no_species;
           "the last box holds 1021 to 1025" >:: last_box_is_short;
           "Scarlet wants shared, its own and its odd-box range"
           >:: wanted_by_scarlet;
           "Sword wants shared and its own" >:: wanted_by_sword;
           "no audit: every box with a wanted species"
           >:: unaudited_plans_every_box;
           "no audit: boxes move whole" >:: unaudited_boxes_move_whole;
           "each odd box is its own range today" >:: odd_boxes_are_single_ranges;
           "a pass takes several boxes" >:: passes_take_several_boxes;
           "one pass is quicker than a range per box" >:: one_pass_is_quicker;
           "a box read under the game is not planned"
           >:: read_box_is_not_planned;
           "a moved copy is registered" >:: moved_counts_as_registered;
           "marked and refused copies need overflow"
           >:: stayed_copies_need_overflow;
           "another game's audit does not count" >:: audit_is_per_game;
           "a marked slot stays" >:: marked_slot_stays;
           "a box moves in groups around a mark" >:: box_moves_around_the_mark;
           "a slot recorded empty does not move" >:: empty_slot_does_not_move;
           "a later observation replaces an earlier one"
           >:: later_observation_replaces;
           "the audit TSV reads back" >:: tsv_round_trip;
           "an audit row's cells" >:: tsv_row_cells;
           "an audit TSV needs its header" >:: tsv_needs_its_header;
           "a sync's observations" >:: observations_read;
           "a slot under two outcomes is an error" >:: slot_under_two_outcomes;
           "a one-box whole sync takes about two minutes"
           >:: one_whole_box_session;
         ])
