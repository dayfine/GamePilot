(* The per-event time limit (Engine_run.Event_time_limit) over the toy game: a
   plan's time_limit_s decodes as the event's own limit, and one under 1 s is
   refused; in a run, an event without its own limit fails past the engine's
   default with event_time_limit, and one whose own limit is longer runs to its
   end. The fake clock makes every handler take 500 s, past the 420 s default,
   so any limit under that cuts it. The fake game notes each event it ran to
   its end. *)

open OUnit2
open Matchers
open Toy_game
open Toy_engine

(* Re-declared so [ppx_test_matcher] derives [match_failure] and
   [match_cause]: a field added to either breaks these checks until they say
   what they expect of it. *)
type cause = Engine_run.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher]

type failure = Failure.t = {
  checkpoint_id : string;
  event_index : int;
  event_id : string;
  reason : Failure.reason;
}
[@@deriving test_matcher]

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
let sleep = {|{"id": "sleep", "kind": "rest"}|}

(* Every handler takes 500 s on this clock. *)
let handler_ms = 500_000

let time_limit : Engine_run.Event_time_limit.t =
  {
    within =
      (fun ~limit_ms f -> if limit_ms < handler_ms then None else Some (f ()));
  }

type fake = { game : Game.t; ran : unit -> string list }

let fake () =
  let ran = ref [] in
  let run (event : Plan.event) =
    ran := event.id :: !ran;
    Ok ()
  in
  let game : Game.t =
    {
      run_own = (fun event _ -> run event);
      run_builtin = run;
      game_actions = [];
      flag_holds = (fun _ -> false);
      position = (fun () -> None);
      pose_matches = None;
      move_to_start = None;
      between_rounds = (fun () -> Ok ());
      save = (fun () -> Ok ());
      reload = (fun () -> Ok ());
      log = ignore;
    }
  in
  { game; ran = (fun () -> List.rev !ran) }

(* Runs [events] under the fake clock: the result, and the events run to their
   end. *)
let run events =
  let f = fake () in
  match decode events with
  | Ok p ->
      let result = Runner.run ~time_limit f.game p.checkpoint in
      (result, f.ran ())
  | Error e -> assert_failure e

let first_event events =
  Result.map (fun (p : Plan.t) -> List.hd p.checkpoint.events) (decode events)

let is_text = equal_to ~printer:Fun.id
let is_count = equal_to ~printer:string_of_int
let is_ids = equal_to ~printer:(String.concat ",")

let is_handler matcher =
  matching (function Failure.Handler c -> Some c | _ -> None) matcher

let is_cut ~event_index ~event_id =
  is_error_and_holds
    (match_failure ~checkpoint_id:(is_text "cf")
       ~event_index:(is_count event_index) ~event_id:(is_text event_id)
       ~reason:
         (is_handler
            (match_cause
               ~code:(is_text Engine_run.Event_time_limit.code)
               ~detail:(is_text "ran past its 420 s limit")
               ~repeats:(equal_to ~printer:string_of_bool false))))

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

let test_default_is_420 _ =
  assert_that Engine_run.Event_time_limit.default_s (is_count 420)

let test_default_cuts_first_event _ =
  assert_that
    (fst (run [ greet; sleep ]))
    (is_cut ~event_index:0 ~event_id:"greet")

let test_default_cut_runs_nothing _ =
  assert_that (snd (run [ greet; sleep ])) (is_ids [])

let test_own_limit_then_default_cuts_next _ =
  assert_that
    (fst (run [ greet_in_time; sleep ]))
    (is_cut ~event_index:1 ~event_id:"sleep")

let test_own_limit_runs_to_its_end _ =
  assert_that (snd (run [ greet_in_time; sleep ])) (is_ids [ "greet" ])

let () =
  run_test_tt_main
    ("time_limit"
    >::: [
           "a plan's time_limit_s: the event's own limit" >:: test_decoded_limit;
           "no time_limit_s: no limit of its own" >:: test_no_limit_decoded;
           "a time_limit_s under 1: refused" >:: test_limit_under_1_refused;
           "the engine's default: 420 s" >:: test_default_is_420;
           "an event past the default: fails with event_time_limit"
           >:: test_default_cuts_first_event;
           "an event past the default: no event runs to its end"
           >:: test_default_cut_runs_nothing;
           "an own limit over the handler's time: the next event is cut"
           >:: test_own_limit_then_default_cuts_next;
           "an own limit over the handler's time: that event runs to its end"
           >:: test_own_limit_runs_to_its_end;
         ])
