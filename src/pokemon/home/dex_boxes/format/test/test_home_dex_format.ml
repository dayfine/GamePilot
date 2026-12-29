open OUnit2
open Matchers
open Home_dex_plan
module Decode = Home_dex_format.Dex_boxes_decode

(* A three-box stand-in for the real layout file: Gengar (94) and Ninetales
   (38) in the overlap section, Snivy (511) for SwSh alone and Rockruff (744)
   for SV alone. Placed from box 261, Gengar's slot is box 261 slot 1. *)
let layout_json =
  Yojson.Safe.from_string
    {|{"sections":[
    {"name":"swsh_sv_overlap","boxes":1,"national_dex_numbers":[94,38]},
    {"name":"swsh_only","boxes":1,"national_dex_numbers":[511]},
    {"name":"sv_only","boxes":1,"national_dex_numbers":[744],"milestones":{}}
  ]}|}

(* Spares come from box 241 only. *)
let source_boxes = [ 241 ]

let selection =
  Result.get_ok
    (Result.bind (Decode.layout layout_json) (fun layout ->
         Dex_layout.select layout ~start:261 ~milestone:"all"))

(* A box of the inventory file: the listed slots from slot 1, the rest null. *)
let box slots =
  `List (slots @ List.init (30 - List.length slots) (fun _ -> `Null))

(* An inventory file with source box 241 as given and the destination boxes
   261–263 empty. *)
let inventory source =
  `Assoc
    [ ("241", box source); ("261", box []); ("262", box []); ("263", box []) ]

let copy national form games =
  `Assoc
    [
      ("national_dex", `Int national);
      ("form", `String form);
      ("games", `List (List.map (fun game -> `String game) games));
    ]

(* A source audit record as a scan writes it, with the review added after the
   copy was checked in HOME. *)
let audited ?review ?(violet_blocked = false) national =
  let fields =
    [
      ("national_dex", `Int national);
      ("violet_blocked", `Bool violet_blocked);
      ("multiple_forms", `Bool true);
    ]
  in
  `Assoc (fields @ Option.to_list (Option.map (fun r -> ("review", r)) review))

let read source =
  Decode.inventory ~source_boxes ~boxes:(241 :: selection.boxes)
    (inventory source)

let moves source =
  Result.map
    (fun observed ->
      (Spare_moves.find ~source_boxes observed selection ~limit:None).moves
      |> List.map (fun (m : Spare_moves.move) ->
             (m.source.slot, m.pokemon.form)))
    (read source)

let standard_gengar = copy 94 "standard" [ "sv"; "swsh" ]

let reviewed_forms _ =
  let input =
    [
      audited 94;
      audited ~review:standard_gengar 94;
      audited ~review:(copy 38 "alolan" [ "sv" ]) 38;
      audited ~review:(copy 38 "kantonian" [ "sv"; "swsh" ]) 38;
    ]
  in
  assert_that (moves input)
    (equal_to (Ok [ (2, "standard"); (4, "kantonian") ]))

let unreviewed _ = assert_that (moves [ audited 94 ]) (equal_to (Ok []))

let violet_block _ =
  let input =
    [
      audited ~violet_blocked:true ~review:standard_gengar 94;
      audited ~violet_blocked:true ~review:(copy 511 "standard" [ "swsh" ]) 511;
    ]
  in
  assert_that (moves input) (equal_to (Ok [ (2, "standard") ]))

let mismatched_review _ =
  assert_that
    (moves [ audited ~review:standard_gengar 38 ])
    (equal_to
       (Error
          "HOME box 241, slot 1: reviewed National Dex number differs from \
           source audit"))

let audit_record_outside_sources _ =
  let observed =
    Decode.inventory ~source_boxes:[] ~boxes:[ 241 ]
      (inventory [ audited ~review:standard_gengar 94 ])
  in
  assert_that (Result.is_error observed) (equal_to true)

(* The stand-in layout with an [odd_box_sync] entry added. *)
let layout_with_sync sync =
  match layout_json with
  | `Assoc fields ->
      `Assoc (fields @ [ ("odd_box_sync", Yojson.Safe.from_string sync) ])
  | json -> json

let odd_box_sync json =
  Result.map
    (fun (layout : Dex_layout.t) ->
      List.map
        (fun (o : Dex_layout.odd_box_sync) ->
          (o.synced_section, o.first, o.last, o.odd_boxes))
        layout.odd_box_sync)
    (Decode.layout json)

let sync_absent _ = assert_that (odd_box_sync layout_json) (equal_to (Ok []))

let sync_present _ =
  let json =
    layout_with_sync
      {|[{"section":"sv_only","national_dex":[906,1025],
          "boxes":[81,83,85,87,89]}]|}
  in
  assert_that (odd_box_sync json)
    (equal_to (Ok [ ("sv_only", 906, 1025, [ 81; 83; 85; 87; 89 ]) ]))

(* The layout file the planner reads by default. *)
let shipped_layout _ =
  let synced =
    Result.bind
      (Repo_io.Repo_files.read_json "docs/roadmap/home-swsh-sv-dex-boxes.json")
      odd_box_sync
  in
  assert_that synced
    (equal_to
       (Ok
          [
            ("sv_only", 906, 1025, [ 81; 83; 85; 87; 89 ]);
            ("swsh_only", 810, 898, [ 73; 75; 77; 79 ]);
          ]))

let sync_wrong_boxes _ =
  let json =
    layout_with_sync
      {|[{"section":"swsh_only","national_dex":[810,898],"boxes":[75,77,79]}]|}
  in
  assert_that (Result.is_error (odd_box_sync json)) (equal_to true)

let sync_overlaps_section _ =
  let json =
    layout_with_sync
      {|[{"section":"sv_only","national_dex":[700,750],"boxes":[67,69]}]|}
  in
  assert_that (odd_box_sync json)
    (equal_to (Error "a section lists species its odd boxes sync"))

let () =
  run_test_tt_main
    ("HOME dex box files"
    >::: [
           "choose the eligible reviewed forms" >:: reviewed_forms;
           "skip an unreviewed source" >:: unreviewed;
           "apply the Violet block per copy" >:: violet_block;
           "reject a stale review" >:: mismatched_review;
           "read audit records in source boxes only"
           >:: audit_record_outside_sources;
           "a layout without odd box sync" >:: sync_absent;
           "read the odd box sync ranges" >:: sync_present;
           "read the shipped layout" >:: shipped_layout;
           "odd boxes must match their range" >:: sync_wrong_boxes;
           "a section may not list a synced species" >:: sync_overlaps_section;
         ])
