(* The loop over a made-up minigame: fill a pail one scoop at a time. A
   scoop adds to the pail only when [leaks] is false; a shake (the recover
   move) stops the leak. No game is played. *)

open OUnit2
open Minigame_loop

type pail = {
  mutable filled : int;
  mutable leaks : bool;
  gone_at : int option; (* the game ends the minigame at this step *)
  fail_at : int option; (* a look fails at this step *)
  mutable looks : int;
  mutable events : string list; (* newest first *)
  mutable clock : float;
}

module Pail = struct
  type look = { filled : int; gone : bool }
  type observation = int
  type memory = { total : int; stalled_at : int list }
  type action = Scoop | Shake
  type press = Scoop_press | Shake_press

  let observe _ ~step:_ (l : look) =
    if l.gone then Ended "pail gone" else Playing l.filled

  let progress m filled =
    { done_ = filled; total = m.total; budget_left = None }

  let decide m ~stalled filled =
    if filled >= m.total then Done
    else if stalled then Move (Recover, Shake)
    else Move (Act, Scoop)

  let notes _ ~step _ = function
    | Scoop -> [ Printf.sprintf "scoop %d" step ]
    | Shake -> [ Printf.sprintf "shake %d" step ]

  let inputs _ _ = function
    | Scoop -> [ Press Scoop_press; Wait_ms 10 ]
    | Shake -> [ Press Shake_press; Wait_ms 30 ]

  let remember m filled = function
    | Scoop -> m
    | Shake -> { m with stalled_at = filled :: m.stalled_at }
end

module Loop = Make (Pail)

let pail ?(leaks = false) ?gone_at ?fail_at () =
  { filled = 0; leaks; gone_at; fail_at; looks = 0; events = []; clock = 0. }

let note p e = p.events <- e :: p.events

let look p () =
  let step = p.looks in
  p.looks <- p.looks + 1;
  if p.fail_at = Some step then Error "no frame"
  else Ok { Pail.filled = p.filled; gone = p.gone_at = Some step }

let act p = function
  | Pail.Scoop_press ->
      note p "press scoop";
      if not p.leaks then p.filled <- p.filled + 1
  | Pail.Shake_press ->
      note p "press shake";
      p.leaks <- false

let steps p =
  {
    Loop.look = look p;
    act = act p;
    wait =
      (fun ms ->
        note p (Printf.sprintf "wait %d" ms);
        p.clock <- p.clock +. float_of_int ms);
    now = (fun () -> p.clock);
    log = (fun line -> note p ("log " ^ line));
  }

let memory total = { Pail.total; stalled_at = [] }

let run ?stall_after ?(max_steps = 50) p total =
  match Loop.run ?stall_after ~max_steps (steps p) (memory total) with
  | Ok outcome -> outcome
  | Error e -> assert_failure ("run failed: " ^ e)

let test_done_when_goal_met _ =
  let p = pail () in
  let outcome = run p 3 in
  assert_equal ~printer:string_of_int 3 outcome.steps;
  assert_bool "goal met" (outcome.ending = Loop.Goal_met);
  assert_equal
    (Some { done_ = 3; total = 3; budget_left = None })
    outcome.progress;
  assert_equal ~printer:(Printf.sprintf "%.0f") 30. outcome.elapsed_ms;
  assert_equal ~printer:(Printf.sprintf "%.0f") 10. outcome.slowest_step_ms

let test_notes_then_inputs_in_order _ =
  let p = pail () in
  ignore (run p 1 : Loop.outcome);
  assert_equal ~printer:(String.concat "; ")
    [ "log scoop 0"; "press scoop"; "wait 10" ]
    (List.rev p.events)

let test_game_ends_it _ =
  let p = pail ~gone_at:2 () in
  let outcome = run p 5 in
  assert_equal ~printer:string_of_int 2 outcome.steps;
  assert_bool "game ended" (outcome.ending = Loop.Game_ended "pail gone");
  assert_equal (Some "log pail gone") (List.nth_opt p.events 0)

let test_failed_look_fails_the_run _ =
  let p = pail ~fail_at:1 () in
  assert_equal (Error "no frame")
    (Result.map (fun _ -> ()) (Loop.run ~max_steps:9 (steps p) (memory 5)))

let test_step_cap _ =
  let p = pail ~leaks:true () in
  let outcome = run ~max_steps:4 p 5 in
  assert_equal ~printer:string_of_int 4 outcome.steps;
  assert_bool "step cap" (outcome.ending = Loop.Step_cap);
  assert_equal ~printer:string_of_int 0 outcome.stalls

(* A leaking pail scores a miss each scoop. With [stall_after:2] the third
   look (two misses after it) is stalled and shakes; then scoops fill it. *)
let test_stall_recovers _ =
  let p = pail ~leaks:true () in
  let outcome = run ~stall_after:2 p 2 in
  assert_equal ~printer:string_of_int 1 outcome.stalls;
  assert_equal [ 0 ] outcome.memory.stalled_at;
  assert_bool "goal met" (outcome.ending = Loop.Goal_met);
  assert_equal ~printer:string_of_int 5 outcome.steps

let test_stall_count_starts_again _ =
  let p = pail ~leaks:true () in
  (* Shake does not stop this leak: keep it leaking. *)
  let steps = steps p in
  let steps =
    {
      steps with
      Loop.act =
        (fun press ->
          steps.act press;
          p.leaks <- true);
    }
  in
  match Loop.run ~stall_after:2 ~max_steps:7 steps (memory 3) with
  | Error e -> assert_failure e
  | Ok outcome ->
      (* misses after looks 0..6: 0 1 2(stall, reset) 1 2(stall) 1 2(stall) *)
      assert_equal ~printer:string_of_int 3 outcome.stalls

let test_no_stall_limit_never_stalls _ =
  let p = pail ~leaks:true () in
  let outcome = run ~max_steps:20 p 2 in
  assert_equal ~printer:string_of_int 0 outcome.stalls;
  assert_equal [] outcome.memory.stalled_at

let () =
  run_test_tt_main
    ("minigame_loop"
    >::: [
           "done when the goal is met" >:: test_done_when_goal_met;
           "notes, then inputs, in order" >:: test_notes_then_inputs_in_order;
           "the game ends it" >:: test_game_ends_it;
           "a failed look fails the run" >:: test_failed_look_fails_the_run;
           "step cap" >:: test_step_cap;
           "a stall recovers" >:: test_stall_recovers;
           "the stall count starts again" >:: test_stall_count_starts_again;
           "no stall limit never stalls" >:: test_no_stall_limit_never_stalls;
         ])
