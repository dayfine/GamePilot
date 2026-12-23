(* Queue_progress: a queue file joined with its progress, and whether anyone
   runs it. Pure: the queue is a file's text, its progress is made by hand. *)

open OUnit2
open Matchers
module P = Program_sequence.Queue_progress
module Q = Program_sequence.Queue_format
module S = Program_sequence.Queue_state

(* An egg with two follow-ups, then a and b, two tries in each of two rounds. *)
let spec_text =
  {|{"format": "gamepilot-queue/1", "id": "q", "title": "Dex",
     "items": [
       {"id": "egg", "title": "Hatch an egg", "program": "p",
        "checkpoint": "egg",
        "on_pass": [{"program": "p", "checkpoint": "deposit"},
                    {"program": "p", "checkpoint": "out"}]},
       {"rounds": 2, "entries": [
         {"id": "a", "program": "p", "checkpoint": "c-a", "attempts": 2},
         {"id": "b", "program": "p", "checkpoint": "c-b", "attempts": 2}]}]}|}

let queue = Result.get_ok (Q.of_json (Yojson.Safe.from_string spec_text))
let fresh = S.init ~run_id:"r" queue

let entry_status id status tries (st : S.t) =
  let set (s : S.entry_state) =
    if s.id = id then { s with status; tries } else s
  in
  { st with entries = List.map set st.entries }

let egg_done = entry_status "egg" S.Passed 1 fresh

type state = P.state = Running | Finished | Stopped of string | Not_running
[@@deriving show]

type entry_state = P.entry_state =
  | Done
  | Running_now
  | Waiting
  | Out_of_tries
  | Stopped_here
[@@deriving show]

let is_state = equal_to ~printer:show_state
let are_states = equal_to ~printer:[%show: entry_state list]

let made ?(run_id = "r") ?(saved_s = 0.) ?(alive = false) st =
  P.make ~run_id ~saved_s ~alive queue st

let entry_states (t : P.t) = List.map (fun (e : P.entry) -> e.state) t.entries

let follow_up_states (t : P.t) =
  List.map (fun (f : P.follow_up) -> f.state) (List.hd t.entries).follow_ups

let test_running _ =
  let t = made ~alive:true egg_done in
  assert_that t.state (is_state Running);
  assert_that (entry_states t) (are_states [ Done; Running_now; Waiting ])

let test_killed _ =
  let t = made egg_done in
  assert_that t.state (is_state Not_running);
  assert_that (entry_states t) (are_states [ Done; Waiting; Waiting ])

let test_stopped _ =
  let t = made ~alive:true (S.stopped_with egg_done "a: blocked") in
  assert_that t.state (is_state (Stopped "a: blocked"));
  assert_that (entry_states t) (are_states [ Done; Stopped_here; Waiting ])

let test_finished _ =
  let st = entry_status "a" S.Spent 4 (entry_status "b" S.Passed 3 egg_done) in
  let t = made ~alive:true st in
  assert_that t.state (is_state Finished);
  assert_that (entry_states t) (are_states [ Done; Out_of_tries; Done ])

let test_following _ =
  let t = made ~alive:true (entry_status "egg" (S.Following 1) 1 fresh) in
  assert_that (entry_states t) (are_states [ Running_now; Waiting; Waiting ]);
  assert_that (follow_up_states t) (are_states [ Done; Running_now ])

let test_live_entries _ =
  let states st =
    List.map (fun (e : P.entry) -> e.state) (P.live_entries queue st)
  in
  assert_that (states egg_done) (are_states [ Done; Running_now; Waiting ])

let test_titles _ =
  assert_that
    (List.map (fun (e : P.entry) -> e.title) (made fresh).entries)
    (equal_to ~printer:[%show: string list] [ "Hatch an egg"; "a"; "b" ])

let test_budgets _ =
  assert_that
    (List.map (fun (e : P.entry) -> e.budget) (made fresh).entries)
    (equal_to ~printer:[%show: int list] [ 1; 4; 4 ])

type process = P.process = { pid : int; age_s : int } [@@deriving show]

let test_ps_line _ =
  let read = List.map P.process_of_ps_line in
  assert_that
    (read
       [
         "  12 Ss   01:05"; "12 S+ 1-02:03:04"; "12 Z 00:01"; "PID STAT ELAPSED";
       ])
    (equal_to ~printer:[%show: process option list]
       [
         Some { pid = 12; age_s = 65 };
         Some { pid = 12; age_s = 93784 };
         None;
         None;
       ])

let test_pid_reused _ =
  let saved_before age_s =
    P.wrote { pid = 1; age_s } ~now_s:1000. ~saved_s:900.
  in
  assert_that
    (List.map saved_before [ 150; 50 ])
    (equal_to ~printer:[%show: bool list]
       ~msg:"started before the save, then after it" [ true; false ])

let inner_run ?(run_id = "item") st =
  {
    (made ~run_id ~alive:true st) with
    series_id = Some (run_id ^ "-1");
    run_folder = Some (run_id ^ "-run");
    console = Some "console-b";
  }

let linked ?console all =
  let list = { (made ~run_id:"list" ~alive:true egg_done) with console } in
  let t = P.with_inner_run (list :: all) list in
  (t.series_id, t.run_folder, t.inner_run_id, t.console)

let is_link =
  equal_to
    ~printer:
      [%show: string option * string option * string option * string option]

let test_inner_run _ =
  assert_that
    (linked [ inner_run egg_done ])
    (is_link (Some "item-1", Some "item-run", Some "item", Some "console-b"))

let test_inner_run_other_checkpoint _ =
  assert_that (linked [ inner_run fresh ]) (is_link (None, None, None, None))

let test_inner_run_other_console _ =
  assert_that
    (linked ~console:"console-a" [ inner_run egg_done ])
    (is_link (None, None, None, Some "console-a"))

let test_inner_run_between_runs _ =
  let between_runs =
    { (inner_run ~run_id:"own" egg_done) with series_id = None }
  in
  assert_that
    (linked [ between_runs; inner_run egg_done ])
    (is_link (None, None, None, None))

let test_inner_run_ambiguous _ =
  assert_that
    (linked [ inner_run egg_done; inner_run ~run_id:"other" egg_done ])
    (is_link (None, None, None, None))

let test_order _ =
  let runs =
    [
      made ~run_id:"old" ~saved_s:1. fresh;
      made ~run_id:"new" ~saved_s:3. fresh;
      made ~run_id:"item" ~saved_s:2. ~alive:true fresh;
      {
        (made ~run_id:"list" ~alive:true fresh) with
        inner_run_id = Some "item";
      };
    ]
  in
  assert_that
    (List.map (fun (t : P.t) -> t.run_id) (P.in_order runs))
    (equal_to ~printer:[%show: string list] [ "list"; "item"; "new"; "old" ])

let () =
  run_test_tt_main
    ("queue_progress"
    >::: [
           "a live queue's next entry is running now" >:: test_running;
           "a dead producer's queue is not running" >:: test_killed;
           "a stopped queue stops at its entry" >:: test_stopped;
           "all passed or spent is finished" >:: test_finished;
           "a passed entry runs its follow-ups" >:: test_following;
           "the list of a queue about to run its next entry"
           >:: test_live_entries;
           "an entry without a title shows its id" >:: test_titles;
           "a budget is the tries of all rounds" >:: test_budgets;
           "ps lines" >:: test_ps_line;
           "a process newer than the save is not the producer"
           >:: test_pid_reused;
           "a list links to the queue running its entry" >:: test_inner_run;
           "no link to a queue at another checkpoint"
           >:: test_inner_run_other_checkpoint;
           "no link to a queue on another console"
           >:: test_inner_run_other_console;
           "no link when two queues match" >:: test_inner_run_ambiguous;
           "no link when one of two matches is between runs"
           >:: test_inner_run_between_runs;
           "running first, then the last saved" >:: test_order;
         ])
