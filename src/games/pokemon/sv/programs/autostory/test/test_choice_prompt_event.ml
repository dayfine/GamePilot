(* Choice_prompt_event.answer_steps: what one answer plays, and proof that the
   League interview's one [answer_prompts] event plays what its 22 events did.
   interview_as_events/ keeps 19.04's question events as they were (a
   [mash_until_prompt], any cursor presses and an A mash per question); the
   plan's [answer_prompts] must expand to the same actions in the same order. *)

open OUnit2
open Matchers
module A = Sv_rules.Action
module U = Yojson.Safe.Util

let interview_plan = "../plans/19.04-league-reception.plan.json"
let interview_events = "interview_as_events/19.04-league-reception.events.json"
let steps_text steps = String.concat "\n" (List.map A.to_string steps)

let event_action json =
  let kind = U.(member "kind" json |> to_string) in
  match
    (Sv_plan_format.action_of_plan ~game:"sv" kind, U.member "args" json)
  with
  | Some read, `Assoc fields -> read ~where:(kind ^ ": ") fields
  | None, _ -> Error (kind ^ " is not an SV event kind")
  | Some _, _ -> Error (kind ^ ": args are not an object")

let all_ok results =
  List.fold_right
    (fun r acc -> Result.bind r (fun x -> Result.map (fun xs -> x :: xs) acc))
    results (Ok [])

let plan_interview () =
  let events =
    U.(
      Yojson.Safe.from_file interview_plan
      |> member "checkpoint" |> member "events" |> to_list)
  in
  let is_answers e = U.(member "kind" e |> to_string) = "answer_prompts" in
  match List.filter is_answers events with
  | [ event ] -> event_action event
  | _ -> Error "19.04 has no single answer_prompts event"

let expansion = function
  | A.Answer_prompts { answers; settle_ms; limit_ms } ->
      Ok
        (Sv_autostory.Choice_prompt_event.answer_steps ~answers ~settle_ms
           ~limit_ms)
  | other -> Error (A.to_string other ^ " is not answer_prompts")

let interview_plays_the_old_events _ =
  let old =
    all_ok
      (List.map event_action
         (U.to_list (Yojson.Safe.from_file interview_events)))
  in
  match (Result.bind (plan_interview ()) expansion, old) with
  | Ok steps, Ok old ->
      assert_that (List.length old) (equal_to 22);
      assert_that steps (equal_to ~printer:steps_text old)
  | Error e, _ | _, Error e -> assert_failure e

let expands_to answers expected _ =
  assert_that
    (Sv_autostory.Choice_prompt_event.answer_steps ~answers ~settle_ms:1
       ~limit_ms:2)
    (equal_to ~printer:steps_text expected)

let prompt = A.Mash_until_prompt { settle_ms = 1; limit_ms = 2 }
let answer = A.Mash_button { button = A; duration_ms = 1_000; wait_ms = 300 }

let tests =
  [
    "an answer at the default row: the prompt and A only"
    >:: expands_to [ 0 ] [ prompt; answer ];
    "a positive answer presses Down"
    >:: expands_to [ 1 ]
          [
            prompt;
            Press_button { button = Down; count = 1; wait_ms = 300 };
            answer;
          ];
    "a negative answer presses Up"
    >:: expands_to [ -2 ]
          [
            prompt;
            Press_button { button = Up; count = 2; wait_ms = 300 };
            answer;
          ];
    "19.04's interview plays its old 22 events"
    >:: interview_plays_the_old_events;
  ]

let () = run_test_tt_main ("Choice_prompt_event" >::: tests)
