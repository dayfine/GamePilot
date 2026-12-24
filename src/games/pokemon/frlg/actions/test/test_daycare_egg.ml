(* The plain Day Care egg actions: daycare_collect_egg's visit legs on
   pokefirered's Four Island tiles, its args, and its talk and ride loop over
   fake game steps; daycare_hatch_egg's args and its ride between two party
   reads. Fakes log each step's name in [calls]; the party reads come from a
   list in turn. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Daycare_step_route
module Collect = Daycare_collect_egg
module Hatch = Daycare_hatch_egg
module Failure = Pokemon_engine.Failure

let man = (16, 14)
let show_tile (x, y) = Printf.sprintf "(%d, %d)" x y
let show_list = String.concat "; "

let legs_of moves =
  List.filter_map (function R.Ride l | R.Walk l -> Some l | _ -> None) moves

(* A fake party read: [reads] in turn, the last one repeated. *)
let reader call reads =
  let reads = ref reads in
  fun () ->
    call "read";
    match !reads with
    | [ last ] -> last
    | r :: rest ->
        reads := rest;
        r
    | [] -> []

(* Collect over fakes: each visit rides [ride] (an [Error] fails it). The
   steps called, in order, and the result. *)
let collected ?(ride = Ok Collect.visit_steps) ~max_steps reads =
  let calls = ref [] in
  let call s = calls := s :: !calls in
  let steps : Collect.game_steps =
    {
      read_party = reader call reads;
      talk_to_man = (fun () -> call "talk");
      ride_visit =
        (fun () ->
          call "ride";
          ride);
      log = ignore;
    }
  in
  let result = Collect.collect steps ~max_steps in
  (List.rev !calls, result)

(* Hatch over fakes: the ride reports [hatches], the way back [leave]. *)
let hatched ~hatches ?(leave = Ok ()) reads =
  let calls = ref [] in
  let call s = calls := s :: !calls in
  let steps : Hatch.game_steps =
    {
      read_party = reader call reads;
      ride_to_hatch =
        (fun ~max_steps ->
          call (Printf.sprintf "ride %d" max_steps);
          hatches);
      back_to_man =
        (fun () ->
          call "back";
          leave);
    }
  in
  let result = Hatch.hatch steps ~max_steps:500 in
  (List.rev !calls, result)

let calls_are expected calls =
  assert_that calls (equal_to ~printer:show_list expected)

let party_is expected = function
  | Ok party -> assert_that party (equal_to ~printer:show_list expected)
  | Error (c : Failure.cause) ->
      assert_failure ("expected a party, failed with " ^ c.code)

let fails_with code = function
  | Error (c : Failure.cause) ->
      assert_that c.code (equal_to ~printer:Fun.id code)
  | Ok party -> assert_failure ("expected " ^ code ^ ", read " ^ show_list party)

let decoded decode json =
  decode (Yojson.Safe.Util.to_assoc (Yojson.Safe.from_string json))

let decodes_to decode json n =
  match decoded decode json with
  | Ok got -> assert_that got (equal_to ~printer:string_of_int n)
  | Error e -> assert_failure e

let parents = [ "pidgeotto"; "lapras" ]
let with_egg = parents @ [ "egg" ]
let six = [ "a"; "b"; "c"; "d"; "e"; "f" ]

let route_tests =
  [
    ( "a visit leaves the man and comes back below him" >:: fun _ ->
      assert_that
        (R.ends_at man (legs_of Collect.visit))
        (equal_to ~printer:show_tile man) );
    ( "the way back from the lap's start ends below the man" >:: fun _ ->
      assert_that
        (R.ends_at (28, 16) (legs_of Collect.back_to_man))
        (equal_to ~printer:show_tile man) );
    ( "a visit counts 274 steps, past one egg cycle of 256" >:: fun _ ->
      assert_that Collect.visit_steps (equal_to ~printer:string_of_int 274) );
    ( "the visit's own count is the route's" >:: fun _ ->
      assert_that (R.steps Collect.visit)
        (equal_to ~printer:string_of_int Collect.visit_steps) );
    ( "the bike goes on, then off below the man" >:: fun _ ->
      let mounts =
        List.concat
          (List.mapi
             (fun i m -> if m = R.Mount_bike then [ i ] else [])
             Collect.visit)
      in
      assert_that mounts
        (equal_to
           ~printer:(fun l -> show_list (List.map string_of_int l))
           [ 0; 18 ]) );
  ]

let collect_tests =
  [
    ( "an egg at the first talk: no ride" >:: fun _ ->
      let calls, result = collected ~max_steps:1000 [ parents; with_egg ] in
      calls_are [ "read"; "talk"; "read" ] calls;
      party_is with_egg result );
    ( "no egg, a visit's ride, then the egg" >:: fun _ ->
      let calls, result =
        collected ~max_steps:1000 [ parents; parents; with_egg ]
      in
      calls_are [ "read"; "talk"; "read"; "ride"; "talk"; "read" ] calls;
      party_is with_egg result );
    ( "no egg by the step limit: fails after the talk past it" >:: fun _ ->
      let calls, result = collected ~max_steps:300 [ parents ] in
      calls_are
        [
          "read"; "talk"; "read"; "ride"; "talk"; "read"; "ride"; "talk"; "read";
        ]
        calls;
      fails_with "daycare_no_egg" result );
    ( "no egg by the step limit: the steps ridden are told" >:: fun _ ->
      match collected ~max_steps:300 [ parents ] with
      | _, Error c ->
          assert_that c.detail
            (equal_to ~printer:Fun.id
               "no egg from the Day Care man in 548 steps (max_steps 300)")
      | _, Ok _ -> assert_failure "expected daycare_no_egg" );
    ( "a full party: nothing pressed" >:: fun _ ->
      let calls, result = collected ~max_steps:1000 [ six ] in
      calls_are [ "read" ] calls;
      fails_with "daycare_party_full" result );
    ( "a failed ride fails the action" >:: fun _ ->
      let calls, result =
        collected ~ride:(Error "SELECT showed a box") ~max_steps:1000
          [ parents ]
      in
      calls_are [ "read"; "talk"; "read"; "ride" ] calls;
      fails_with "daycare_ride_failed" result );
    ( "a party read that changed otherwise fails" >:: fun _ ->
      let calls, result =
        collected ~max_steps:1000 [ parents; [ "pidgeotto" ] ]
      in
      calls_are [ "read"; "talk"; "read" ] calls;
      fails_with "daycare_party_changed" result );
    ( "args: max_steps" >:: fun _ ->
      decodes_to Collect.decode {|{"max_steps": 2000}|} 2000 );
    ( "args: none, the default" >:: fun _ ->
      decodes_to Collect.decode {|{}|} 6000 );
    ( "args: max_steps 0 is refused" >:: fun _ ->
      assert_that
        (Result.is_error (decoded Collect.decode {|{"max_steps": 0}|}))
        (equal_to ~printer:string_of_bool true) );
  ]

let hatch_tests =
  [
    ( "the egg hatches: back to the man, the party read again" >:: fun _ ->
      let calls, result =
        hatched ~hatches:(Ok true) [ with_egg; parents @ [ "paras" ] ]
      in
      calls_are [ "read"; "ride 500"; "back"; "read" ] calls;
      party_is (parents @ [ "paras" ]) result );
    ( "no egg in the party: nothing ridden" >:: fun _ ->
      let calls, result = hatched ~hatches:(Ok true) [ parents ] in
      calls_are [ "read" ] calls;
      fails_with "daycare_no_egg" result );
    ( "no hatch in the step limit" >:: fun _ ->
      let calls, result = hatched ~hatches:(Ok false) [ with_egg ] in
      calls_are [ "read"; "ride 500" ] calls;
      fails_with "daycare_no_hatch" result );
    ( "the bike did not go on" >:: fun _ ->
      let calls, result =
        hatched ~hatches:(Error "SELECT showed a box") [ with_egg ]
      in
      calls_are [ "read"; "ride 500" ] calls;
      fails_with "daycare_ride_failed" result );
    ( "the way back failed" >:: fun _ ->
      let calls, result =
        hatched ~hatches:(Ok true) ~leave:(Error "no bike") [ with_egg ]
      in
      calls_are [ "read"; "ride 500"; "back" ] calls;
      fails_with "daycare_ride_failed" result );
    ( "still as many eggs after" >:: fun _ ->
      let calls, result = hatched ~hatches:(Ok true) [ with_egg; with_egg ] in
      calls_are [ "read"; "ride 500"; "back"; "read" ] calls;
      fails_with "daycare_not_hatched" result );
    ( "args: max_steps" >:: fun _ ->
      decodes_to Hatch.decode {|{"max_steps": 300}|} 300 );
    ("args: none, the default" >:: fun _ -> decodes_to Hatch.decode {|{}|} 10600);
  ]

let () =
  run_test_tt_main ("daycare_egg" >::: route_tests @ collect_tests @ hatch_tests)
