(* The per-event time limit's plan field over the toy game: a plan's
   time_limit_s decodes as the event's own limit, and one under 1 s is
   refused. *)

open OUnit2
open Matchers
open Toy_game
open Toy_engine

let plan events =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "toy", "execution": {},
       "checkpoint": {"id": "cf", "title": "Cat farm", "events": [%s]}}|}
    (String.concat ", " events)

let decode events =
  Plan_decode.decode ~source:"toy.plan.json"
    (Yojson.Safe.from_string (plan events))

let greet = {|{"id": "greet", "kind": "talk"}|}
let greet_in_time = {|{"id": "greet", "kind": "talk", "time_limit_s": 600}|}

let first_event events =
  Result.map (fun (p : Plan.t) -> List.hd p.checkpoint.events) (decode events)

let is_text = equal_to ~printer:Fun.id
let is_count = equal_to ~printer:string_of_int

let test_decoded_limit _ =
  assert_that
    (first_event [ greet_in_time ])
    (is_ok_and_holds
       (field
          (fun (e : Plan.event) -> e.time_limit_s)
          (is_some_and (is_count 600))))

let test_no_limit_decoded _ =
  assert_that (first_event [ greet ])
    (is_ok_and_holds (field (fun (e : Plan.event) -> e.time_limit_s) is_none))

let test_limit_under_1_refused _ =
  assert_that
    (decode [ {|{"id": "x", "kind": "talk", "time_limit_s": 0}|} ])
    (is_error_and_holds
       (is_text
          "toy.plan.json: checkpoint.events[0].time_limit_s is 0, not 1 or \
           more."))

let () =
  run_test_tt_main
    ("time_limit"
    >::: [
           "a plan's time_limit_s: the event's own limit" >:: test_decoded_limit;
           "no time_limit_s: no limit of its own" >:: test_no_limit_decoded;
           "a time_limit_s under 1: refused" >:: test_limit_under_1_refused;
         ])
