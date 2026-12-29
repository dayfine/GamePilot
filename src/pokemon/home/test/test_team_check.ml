(* Team_check and Team_check_session on HOME box captures of 2026-12-09
   (images/README.md, the same frames as test_icon_match): templates harvested
   from the living dex's boxes 1 to 9 (National Dex 1-150), the team read from
   other copies in spare box 297 (row 3: Gastly, Ninetales, Rhydon, Blastoise,
   Dodrio, Sandslash) and layout box 261 (row 1: Charmander, a Charizard in
   Charmeleon's slot, two empty slots, an Alolan Raichu, Clefairy). *)

open Pokemon_home
open Matchers

let fixtures = Image_probe_fixtures.read_image_probes "icons.probes.jsonl"

let image_frame box : Wire.frame =
  {
    seq = 1;
    t_ms = 0.;
    probes = List.assoc (Printf.sprintf "./icons-box-%d.png" box) fixtures;
  }

(* The living dex's first boxes; their frames are from when it began at box 1. *)
let living = [ 21; 23; 25; 27; 29 ]
let captured = living @ [ 261; 297 ]
let frame_of box = image_frame (if List.mem box living then box - 20 else box)

let fake_game_steps () : Team_check_session.game_steps * int list ref =
  let opened = ref [] in
  ( {
      open_box =
        (fun box ->
          opened := box :: !opened;
          if List.mem box captured then Ok (frame_of box)
          else Error (Printf.sprintf "no capture of box %d" box));
      log = ignore;
    },
    opened )

let member species national_dex : Team_check.member = { species; national_dex }

(* Box 297's row 3, listed in another order. *)
let row_3_team =
  [
    member "Blastoise" 9;
    member "Sandslash" 28;
    member "Ninetales" 38;
    member "Dodrio" 85;
    member "Gastly" 92;
    member "Rhydon" 112;
  ]

let config box slots : Team_check_session.config =
  { box; slots; template_boxes = living }

let run box slots team =
  let steps, opened = fake_game_steps () in
  let result = Team_check_session.check steps (config box slots) team in
  (result, List.rev !opened)

let test_team_holds _ =
  let result, opened = run 297 (Team_check_session.row_slots 3) row_3_team in
  assert_that opened
    (elements_are (List.map (fun b -> equal_to b) (living @ [ 297 ])));
  match result with
  | Ok v -> assert_that (Team_check.holds v) (equal_to true)
  | Error e -> OUnit2.assert_failure e

let missing_and_extra (v : Team_check.verdict) =
  ( List.map (fun (m : Team_check.member) -> m.national_dex) v.missing,
    List.map (fun (s : Team_check.slot_reading) -> s.slot) v.extra )

let test_team_differs _ =
  let team =
    [
      member "Charmander" 4;
      member "Charmeleon" 5;
      member "Charizard" 6;
      member "Pikachu" 25;
      member "Raichu" 26;
      member "Clefairy" 35;
    ]
  in
  match run 261 (Team_check_session.row_slots 1) team with
  | Ok v, _ ->
      assert_that (Team_check.holds v) (equal_to false);
      assert_that (missing_and_extra v) (equal_to ([ 5; 25; 26 ], [ 3; 4; 5 ]))
  | Error e, _ -> OUnit2.assert_failure e

let test_no_template _ =
  let steps, _ = fake_game_steps () in
  let cfg =
    {
      (config 297 (Team_check_session.row_slots 3)) with
      template_boxes = [ 21; 23 ];
    }
  in
  assert_that
    (Team_check_session.check steps cfg row_3_team)
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "no icon template for Dodrio (#0085): the living dex's box 25 slot \
           25 did not read filled, or that box was not harvested"))

let test_box_unread _ =
  match run 91 (Team_check_session.row_slots 1) row_3_team with
  | Error e, _ ->
      assert_that e (equal_to ~printer:Fun.id "no capture of box 91")
  | Ok _, _ -> OUnit2.assert_failure "box 91 has no capture"

let guess national_dex : Icon_match.guess =
  { national_dex; score = 0.95; margin = 0.3 }

let reading slot national_dex : Team_check.slot_reading =
  { slot; reading = Species (guess national_dex) }

(* The team names Rhydon once: a second copy is an extra and Gastly is missing. *)
let test_one_copy_too_many _ =
  let slots =
    [
      reading 1 9;
      reading 2 28;
      reading 3 38;
      reading 4 85;
      reading 5 112;
      reading 6 112;
    ]
  in
  let v = Team_check.check row_3_team slots in
  assert_that (missing_and_extra v) (equal_to ([ 92 ], [ 6 ]));
  assert_that
    (Team_check.report row_3_team v)
    (elements_are
       (List.map
          (fun l -> equal_to ~printer:Fun.id l)
          [
            "slot 1: Blastoise (#0009 0.950, +0.300)";
            "slot 2: Sandslash (#0028 0.950, +0.300)";
            "slot 3: Ninetales (#0038 0.950, +0.300)";
            "slot 4: Dodrio (#0085 0.950, +0.300)";
            "slot 5: Rhydon (#0112 0.950, +0.300)";
            "slot 6: Rhydon (#0112 0.950, +0.300)";
            "missing: Gastly (#0092)";
            "extra: slot 6: Rhydon (#0112 0.950, +0.300)";
          ]))

let test_unlisted_species _ =
  let slots =
    [
      { (reading 1 25) with slot = 1 }; { Team_check.slot = 2; reading = Empty };
    ]
  in
  let v = Team_check.check [ member "Pikachu" 25; member "Raichu" 26 ] slots in
  assert_that (missing_and_extra v) (equal_to ([ 26 ], [ 2 ]))

let team_json members =
  `Assoc
    [ ("format", `String "gamepilot-home-team/1"); ("members", `List members) ]

let member_json species n =
  `Assoc [ ("species", `String species); ("national_dex", `Int n) ]

let test_of_json _ =
  assert_that
    (Team_check.of_json (team_json [ member_json "Sylveon" 700 ]))
    (is_ok_and_holds (equal_to [ member "Sylveon" 700 ]))

let test_of_json_range _ =
  assert_that
    (Team_check.of_json (team_json [ member_json "Missingno" 0 ]))
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "team: members[0].national_dex 0 (Missingno) is not 1 to 1025"))

let test_of_json_empty _ =
  assert_that
    (Team_check.of_json (team_json []))
    (is_error_and_holds (equal_to ~printer:Fun.id "team: no members"))

let test_living_dex_place _ =
  assert_that
    (List.map Team_check_session.living_dex_place [ 1; 30; 31; 911; 1025 ])
    (equal_to [ (21, 1); (21, 30); (23, 1); (81, 11); (89, 5) ])

let () =
  OUnit2.run_test_tt_main
    OUnit2.(
      "team_check"
      >::: [
             "box 297 row 3 holds the team, in another order"
             >:: test_team_holds;
             "box 261 row 1: missing members, empty and unknown slots"
             >:: test_team_differs;
             "a member with no template is an error" >:: test_no_template;
             "a box that does not open is an error" >:: test_box_unread;
             "one copy too many" >:: test_one_copy_too_many;
             "a species the team does not list" >:: test_unlisted_species;
             "team file" >:: test_of_json;
             "team file: national_dex out of range" >:: test_of_json_range;
             "team file: no members" >:: test_of_json_empty;
             "living dex place" >:: test_living_dex_place;
           ])
