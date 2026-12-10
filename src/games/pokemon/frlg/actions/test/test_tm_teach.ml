(* The teach_move action: its args and the item's move (pure), and one teach
   on Level_up's fake game steps (Level_up_fake: a scripted console that
   answers each look in order and records each step taken). [teach_game_steps]
   fakes the rest around it: the member's moves read before and after, the TM
   case, the member chosen, the TM's scene and the close, recorded beside
   Level_up's. *)

open OUnit2
open Matchers
open Frlg_actions
open Pokemon_level_up_fake
open Level_up_fake

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let text = equal_to ~printer:Fun.id
let code = field (fun (c : Pokemon_engine.Failure.cause) -> c.code)
let failed c = is_error_and_holds (code (text c))
let decode json = Tm_teach.decode (obj json)
let described d = is_ok_and_holds (field Tm_teach.describe (text d))

let decoding =
  [
    ( "an HM to a species, forgetting a move" >:: fun _ ->
      assert_that
        (decode
           {|{"item": "hm07", "species": "blastoise", "replacing": "bite"}|})
        (described "hm07 to blastoise, forgetting bite") );
    ( "a TM to a slot" >:: fun _ ->
      assert_that
        (decode {|{"item": "tm03", "target_slot": 4}|})
        (described "tm03 to slot 4") );
    ( "not a TM or HM: bad_args" >:: fun _ ->
      assert_that
        (decode {|{"item": "hm09", "target_slot": 4}|})
        (failed "bad_args") );
    ( "no member: bad_args" >:: fun _ ->
      assert_that (decode {|{"item": "hm07"}|}) (failed "bad_args") );
  ]

(* Two TMs and two HMs stand for the 58: item_move counts by number. *)
let moves : Tm_teach.moves =
  {
    tm_names =
      List.init 50 (fun i -> if i = 2 then "WATER PULSE" else "TM")
      @ [
          "CUT";
          "FLY";
          "SURF";
          "STRENGTH";
          "FLASH";
          "ROCK SMASH";
          "WATERFALL";
          "DIVE";
        ];
    move_names =
      [
        ("water-pulse", "WATER PULSE");
        ("surf", "SURF");
        ("strength", "STRENGTH");
        ("waterfall", "WATERFALL");
      ];
  }

let item_moves =
  let reads item expected =
    item >:: fun _ ->
    assert_that
      (Tm_teach.item_move moves item)
      (equal_to
         ~printer:(function Some (s, n) -> s ^ "/" ^ n | None -> "none")
         expected)
  in
  [
    reads "hm07" (Some ("waterfall", "WATERFALL"));
    reads "tm03" (Some ("water-pulse", "WATER PULSE"));
    reads "hm09" None;
    reads "tm1" None;
    ( "the HMs' moves the table names" >:: fun _ ->
      assert_that (Tm_teach.hm_moves moves)
        (elements_are (List.map text [ "surf"; "strength"; "waterfall" ])) );
  ]

let blastoise = [ "bite"; "strength"; "surf"; "blizzard" ]
let taught = [ "waterfall"; "strength"; "surf"; "blizzard" ]

let teach_game_steps ?(in_case = true) ~before ~after g : Tm_teach.game_steps =
  let reads = ref [ before; after ] in
  {
    read_moves =
      (fun ~slot ->
        note g (Printf.sprintf "moves %d" slot);
        match !reads with
        | m :: rest ->
            reads := rest;
            Ok m
        | [] -> Ok []);
    open_item =
      (fun ~item ->
        note g ("open " ^ item);
        Ok in_case);
    choose_member = (fun ~slot -> Ok (note g (Printf.sprintf "member %d" slot)));
    level_up = fake_game_steps g;
    through_scene = (fun () -> Ok (note g "scene"));
    close_case = (fun () -> Ok (note g "close"));
    log = ignore;
  }

let waterfall_list : Pokemon_battle.Level_up.forget_list =
  { offered = Some "waterfall"; known = List.map Option.some blastoise }

let teach ?in_case ?(before = blastoise) ?(after = taught)
    ?(lists = [ waterfall_list ]) ?(replacing = Some "bite") looks =
  let g = game ~lists looks in
  let r =
    Tm_teach.run
      (teach_game_steps ?in_case ~before ~after g)
      ~hm_moves:[ "surf"; "strength"; "waterfall" ]
      ~slot:4 ~item:"hm07" ~move:"waterfall" replacing
  in
  (r, List.rev g.trace)

let ended o =
  is_ok_and_holds
    (equal_to
       ~printer:(function Tm_teach.Known -> "known" | Learned -> "learned")
       o)

let case name ?in_case ?before ?after ?lists ?replacing looks result trace =
  name >:: fun _ ->
  let r, seen = teach ?in_case ?before ?after ?lists ?replacing looks in
  assert_that r result;
  assert_that seen (elements_are (List.map text trace))

let opened = [ "moves 4"; "open hm07"; "member 4" ]

let runs =
  [
    case "Bite forgotten for Waterfall, then the moves read again"
      [ Move_prompt ] (ended Learned)
      (opened @ [ "yes"; "forget 0"; "scene"; "close"; "moves 4" ]);
    case "the list shows at once: Bite forgotten" [ Forget_list ]
      (ended Learned)
      (opened @ [ "forget 0"; "scene"; "close"; "moves 4" ]);
    case "a free slot: the scene, nothing forgotten" [ Timed_out ]
      ~before:[ "strength"; "surf"; "blizzard" ]
      ~after:[ "strength"; "surf"; "blizzard"; "waterfall" ]
      (ended Learned)
      (opened @ [ "scene"; "close"; "moves 4" ]);
    case "known already: nothing pressed" [] ~before:taught (ended Known)
      [ "moves 4" ];
    case "four moves, none named: refused before the bag" [] ~replacing:None
      (failed "teach_refused") [ "moves 4" ];
    case "an HM move named: refused before the bag" [] ~replacing:(Some "surf")
      (failed "teach_refused") [ "moves 4" ];
    case "a move it does not know: refused" [] ~replacing:(Some "tackle")
      (failed "teach_refused") [ "moves 4" ];
    case "not in the case" [] ~in_case:false (failed "not_in_case")
      [ "moves 4"; "open hm07" ];
    case "the list offers another move: left, failed" [ Move_prompt ]
      ~lists:[ { waterfall_list with offered = Some "dive" } ]
      (failed "teach_failed")
      (opened @ [ "yes"; "leave" ]);
    case "back with Bite still known: not learned" [ Back ] ~after:blastoise
      (failed "not_learned")
      (opened @ [ "close"; "moves 4" ]);
  ]

let () = run_test_tt_main ("tm teach" >::: decoding @ item_moves @ runs)
