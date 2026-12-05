open OUnit2
open Matchers
open Home_dex_plan

(* A three-box stand-in for the real layout: the overlap section holds Gengar
   (94) before Ninetales (38), out of National Dex order as the real layout's
   sections are against each other; SwSh's own section holds Snivy (511) and
   SV's own holds Rockruff (744). From box 261 the targets are box 261 slots 1
   and 2, box 262 slot 1 and box 263 slot 1. *)
let layout : Dex_layout.t =
  let section name species : Dex_layout.section =
    let games = Result.get_ok (Dex_layout.section_games name) in
    { name; boxes = 1; species; games }
  in
  {
    sections =
      [
        section "swsh_sv_overlap" [ 94; 38 ];
        section "swsh_only" [ 511 ];
        section "sv_only" [ 744 ];
      ];
    sv_milestones = [];
  }

(* Spares come from box 241 only. *)
let source_boxes = [ 241 ]

let selection =
  Result.get_ok
    (Dex_layout.select layout ~source_boxes ~start:261 ~milestone:"all")

let copy national form games : Home_box.pokemon = { national; form; games }
let gengar = copy 94 "standard" [ "sv"; "swsh" ]
let ninetales = copy 38 "kantonian" [ "sv"; "swsh" ]
let snivy = copy 511 "standard" [ "swsh" ]
let rockruff = copy 744 "standard" [ "sv" ]

(* A reading of whole boxes: the listed slots from slot 1, the rest empty. *)
let box number slots =
  ( number,
    slots
    @ List.init
        (Home_box.capacity - List.length slots)
        (fun _ -> Home_box.Empty) )

let reading boxes = Home_box.observed boxes
let filled p = Home_box.Occupied p

(* Every destination box read: the four targets as given. *)
let destinations ~gengar_slot ~ninetales_slot ~snivy_slot ~rockruff_slot =
  [
    box 261 [ gengar_slot; ninetales_slot ];
    box 262 [ snivy_slot ];
    box 263 [ rockruff_slot ];
  ]

let missing_nationals observed =
  Missing_targets.find observed selection
  |> Result.map
       (List.map (fun (m : Missing_targets.missing) -> m.target.national))

let audit_in_dex_order _ =
  let observed =
    reading
      (destinations ~gengar_slot:Empty ~ninetales_slot:Empty ~snivy_slot:Empty
         ~rockruff_slot:Empty)
  in
  assert_that (missing_nationals observed) (equal_to (Ok [ 38; 94; 511; 744 ]))

let audit_skips_filled _ =
  let observed =
    reading
      (destinations ~gengar_slot:(filled gengar)
         ~ninetales_slot:(filled ninetales) ~snivy_slot:(filled snivy)
         ~rockruff_slot:Empty)
  in
  assert_that (missing_nationals observed) (equal_to (Ok [ 744 ]))

let audit_lists_wrong_occupant _ =
  let alolan = copy 38 "alolan" [ "sv" ] in
  let observed =
    reading
      (destinations ~gengar_slot:(filled gengar) ~ninetales_slot:(filled alolan)
         ~snivy_slot:(filled snivy) ~rockruff_slot:(filled rockruff))
  in
  let occupants =
    Result.map
      (List.map (fun (m : Missing_targets.missing) -> m.occupant))
      (Missing_targets.find observed selection)
  in
  assert_that occupants (equal_to (Ok [ filled alolan ]))

let audit_rejects_unread _ =
  let observed =
    reading
      (destinations ~gengar_slot:(filled gengar) ~ninetales_slot:Unknown
         ~snivy_slot:(filled snivy) ~rockruff_slot:(filled rockruff))
  in
  assert_that
    (missing_nationals observed)
    (equal_to (Error "missing audit requires a reading of HOME box 261, slot 2"))

let empty_destinations =
  destinations ~gengar_slot:Empty ~ninetales_slot:Empty ~snivy_slot:Empty
    ~rockruff_slot:Empty

let move_sources sources =
  let observed = reading (box 241 sources :: empty_destinations) in
  (Spare_moves.find ~source_boxes observed selection ~limit:None).moves
  |> List.map (fun (m : Spare_moves.move) -> (m.source.slot, m.pokemon.form))

let first_fitting_spare _ =
  let alolan = copy 38 "alolan" [ "sv" ] in
  assert_that
    (move_sources [ filled alolan; filled ninetales; filled ninetales ])
    (equal_to [ (2, "kantonian") ])

let spare_needs_every_game _ =
  let swsh_gengar = copy 94 "standard" [ "swsh" ] in
  assert_that
    (move_sources [ filled swsh_gengar; filled snivy ])
    (equal_to [ (2, "standard") ])

(* The one-move batch that takes the Gengar in box 241 slot 1 to box 261 slot
   1, and readings after it. *)
let gengar_batch () =
  let observed = reading (box 241 [ filled gengar ] :: empty_destinations) in
  let moves = Spare_moves.find ~source_boxes observed selection ~limit:None in
  let route = Batch_route.route ~limit:10 moves.moves in
  Result.get_ok (Batch_check.batch route 1)

let check_after target_slot =
  Batch_check.check (gengar_batch ())
    (reading [ box 241 []; box 261 [ target_slot ] ])

let check_passes _ = assert_that (check_after (filled gengar)) (equal_to [])

let check_needs_exact_form _ =
  let mega = copy 94 "mega" [ "sv"; "swsh" ] in
  let places =
    List.map
      (fun (f : Batch_check.failure) -> (f.place.box, f.place.slot))
      (check_after (filled mega))
  in
  assert_that places (equal_to [ (261, 1) ])

let default_sources _ =
  let expected =
    List.init 20 (fun i -> 241 + i) @ List.init 35 (fun i -> 2 * (i + 1))
  in
  assert_that (Source_boxes.parse Source_boxes.default) (equal_to (Ok expected))

let bad_source_item _ =
  assert_that
    (Source_boxes.parse "241-260,x")
    (equal_to (Error "bad source box item x"))

let destination_off_sources _ =
  let chosen =
    Dex_layout.select layout ~source_boxes:[ 262 ] ~start:261 ~milestone:"all"
  in
  assert_that
    (Result.map (fun (s : Dex_layout.selection) -> s.range) chosen)
    (equal_to (Error "destination range overlaps source box 262"))

let () =
  run_test_tt_main
    ("HOME dex box plan"
    >::: [
           "audit lists missing targets in National Dex order"
           >:: audit_in_dex_order;
           "audit leaves out filled targets" >:: audit_skips_filled;
           "audit lists a wrong form with its occupant"
           >:: audit_lists_wrong_occupant;
           "audit rejects an unread target slot" >:: audit_rejects_unread;
           "move the first spare that fits" >:: first_fitting_spare;
           "a spare must enter every game of its target"
           >:: spare_needs_every_game;
           "a batch check passes on the moved copy" >:: check_passes;
           "a batch check needs the exact form" >:: check_needs_exact_form;
           "the default source boxes" >:: default_sources;
           "a bad source box item is an error" >:: bad_source_item;
           "the destination may not cover a source box"
           >:: destination_off_sources;
         ])
