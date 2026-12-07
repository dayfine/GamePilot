(* The runner's end save (Runner.run's save_end, Engine_run.End_save) over the
   toy game: a passing run over the whole checkpoint saves once, after its last
   event; a failed run, a run from a later event or a run without save_end
   saves nothing; a failed save fails the run at "save" with save_failed. The
   fake game stands in for a game's handlers: each event and each save is
   noted in its calls, an event named in [failing] fails, and [save] answers
   as told. Its sign in sight (the toy's end place) is [sign] until an event
   runs, then "inn". *)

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

(* What the fake game was asked to do, in order. *)
type call = Ran of string | Saved [@@deriving show]

let plan =
  {|{"format": "gamepilot-checkpoint/1", "game": "toy", "execution": {},
     "checkpoint": {"id": "cf", "title": "Cat farm",
       "metadata": {"postconditions": {"sign": "inn"}},
       "events": [{"id": "greet", "kind": "talk"}, {"id": "sleep", "kind": "rest"}]}}|}

let checkpoint () =
  match
    Plan_decode.decode ~source:"toy.plan.json" (Yojson.Safe.from_string plan)
  with
  | Ok p -> p
  | Error e -> failwith e

type fake = { game : Game.t; calls : unit -> call list; moved : bool ref }

let fake ?(failing = []) ?(save = fun () -> Ok ()) () =
  let calls = ref [] and moved = ref false in
  let ran (event : Plan.event) =
    calls := Ran event.id :: !calls;
    moved := true;
    if List.mem event.id failing then
      Error (Engine_run.Failure.cause "blocked" "the way is shut")
    else Ok ()
  in
  let game : Game.t =
    {
      run_own = (fun event _ -> ran event);
      run_builtin = ran;
      game_actions = [];
      flag_holds = (fun _ -> false);
      position = (fun () -> None);
      pose_matches = None;
      move_to_start = None;
      between_rounds = (fun () -> Ok ());
      save =
        (fun () ->
          calls := Saved :: !calls;
          save ());
      reload = (fun () -> Ok ());
      log = ignore;
    }
  in
  { game; calls = (fun () -> List.rev !calls); moved }

(* The toy's end place read: the sign [sign] before any event, "inn" after. *)
let end_state ~sign (f : fake) =
  let observe _ : Toy_rules.Postconditions.reads =
    {
      gold_now = None;
      start = None;
      set = [];
      in_sight = (if !(f.moved) then Some "inn" else sign);
    }
  in
  Option.map (fun p -> (p, observe)) (checkpoint ()).postconditions

let run ?events ?save_end ?(sign = None) (f : fake) =
  Runner.run ?events ?save_end
    ~end_state:(Option.get (end_state ~sign f))
    f.game (checkpoint ()).checkpoint

let saves (f : fake) = List.length (List.filter (( = ) Saved) (f.calls ()))
let is_count = equal_to ~printer:string_of_int
let is_calls = equal_to ~printer:[%show: call list]

let failing_save () =
  Error (Engine_run.Failure.cause ~repeats:true "menu_closed" "no main menu")

let test_pass_passes _ =
  let f = fake () in
  assert_that (run ~save_end:true f) is_ok

let test_pass_saves_once _ =
  let f = fake () in
  ignore (run ~save_end:true f);
  assert_that (saves f) (is_count 1)

let test_save_after_events _ =
  let f = fake () in
  ignore (run ~save_end:true f);
  assert_that (f.calls ()) (is_calls [ Ran "greet"; Ran "sleep"; Saved ])

let test_no_save_end _ =
  let f = fake () in
  ignore (run f);
  assert_that (saves f) (is_count 0)

let test_failed_run_no_save _ =
  let f = fake ~failing:[ "sleep" ] () in
  ignore (run ~save_end:true f);
  assert_that (saves f) (is_count 0)

let test_later_event_no_save _ =
  let f = fake () in
  ignore
    (run ~save_end:true
       ~events:{ Engine_run.Event_range.first = 1; last = None }
       f);
  assert_that (saves f) (is_count 0)

let test_at_end_saves _ =
  let f = fake () in
  ignore (run ~save_end:true ~sign:(Some "inn") f);
  assert_that (f.calls ()) (is_calls [ Saved ])

let is_handler matcher =
  matching (function Failure.Handler c -> Some c | _ -> None) matcher

let test_failed_save_fails _ =
  let f = fake ~save:failing_save () in
  assert_that (run ~save_end:true f)
    (is_error_and_holds
       (match_failure
          ~checkpoint_id:(equal_to ~printer:Fun.id "cf")
          ~event_index:(is_count 2)
          ~event_id:(equal_to ~printer:Fun.id "save")
          ~reason:
            (is_handler
               (match_cause
                  ~code:(equal_to ~printer:Fun.id "save_failed")
                  ~detail:(equal_to ~printer:Fun.id "menu_closed: no main menu")
                  ~repeats:(equal_to ~printer:string_of_bool true)))))

let test_save_failed_code_kept_once _ =
  let save () = Error (Engine_run.Failure.cause "save_failed" "no Yes/No") in
  let f = fake ~save () in
  assert_that (run ~save_end:true f)
    (is_error_and_holds
       (field
          (fun (failure : Failure.t) -> failure.reason)
          (is_handler
             (match_cause ~code:__
                ~detail:(equal_to ~printer:Fun.id "no Yes/No")
                ~repeats:(equal_to ~printer:string_of_bool false)))))

let () =
  run_test_tt_main
    ("end_save"
    >::: [
           "a passing run with save_end passes" >:: test_pass_passes;
           "a passing run with save_end saves once" >:: test_pass_saves_once;
           "the save comes after the last event" >:: test_save_after_events;
           "without save_end nothing is saved" >:: test_no_save_end;
           "a failed run saves nothing" >:: test_failed_run_no_save;
           "a run from a later event saves nothing" >:: test_later_event_no_save;
           "a run already at its end saves, no event run" >:: test_at_end_saves;
           "a failed save fails the run at save, save_failed"
           >:: test_failed_save_fails;
           "a game's save_failed cause is not named twice"
           >:: test_save_failed_code_kept_once;
         ])
