(* Effects.within_time over a fake daemon whose clock moves 100 ms per batch: a
   loop that never ends is cut at its first batch past the limit, its probes
   unsubscribed; one that ends in time keeps its result; a nested call's limit
   and its caller's each cut only their own. *)

open OUnit2
open Matchers

type daemon = { sent : int; unsubscribed : string list }

(* Runs [f] against the fake daemon: what it returned, and what the daemon
   saw. *)
let fake_daemon f =
  let clock = ref 0. and sent = ref 0 and unsubscribed = ref [] in
  let result =
    Effect.Deep.match_with f ()
      {
        retc = Fun.id;
        exnc = raise;
        effc =
          (fun (type a) (eff : a Effect.t) ->
            match eff with
            | Effects.Now ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    Effect.Deep.continue k !clock)
            | Effects.Submit _ ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    incr sent;
                    clock := !clock +. 100.;
                    Effect.Deep.continue k
                      {
                        Wire.batch_id = string_of_int !sent;
                        t_ms = !clock;
                        seq = !sent;
                      })
            | Effects.Subscribe specs ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    Effect.Deep.continue k
                      (List.map (fun (p : Wire.probe_spec) -> p.id) specs))
            | Effects.Unsubscribe ids ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    unsubscribed := ids @ !unsubscribed;
                    Effect.Deep.continue k ids)
            | _ -> None);
      }
  in
  (result, { sent = !sent; unsubscribed = !unsubscribed })

let probe_spec =
  Wire.color_stats_probe ~id:"p"
    ~box:{ x = 0.; y = 0.; w = 1.; h = 1. }
    ~delivery:Latest

let rec press_forever () =
  ignore (Effects.submit [] : Wire.batch_done);
  press_forever ()

let press_once () =
  ignore (Effects.submit [] : Wire.batch_done);
  "done"

(* A loop that never ends, under 1 s, holding a probe. *)
let cut () =
  fake_daemon (fun () ->
      Effects.within_time ~limit_ms:1_000 (fun () ->
          Effects.with_probes [ probe_spec ] press_forever))

let in_time () =
  fake_daemon (fun () -> Effects.within_time ~limit_ms:1_000 press_once)

(* An endless loop under an inner limit of [inner] ms, itself under an outer
   limit of [outer] ms. *)
let nested ~outer ~inner =
  fake_daemon (fun () ->
      Effects.within_time ~limit_ms:outer (fun () ->
          Effects.within_time ~limit_ms:inner press_forever))

let rec press n =
  if n > 0 then (
    ignore (Effects.submit [] : Wire.batch_done);
    press (n - 1))

(* 5 presses, 20 more outside the limit, then a loop that never ends: under 1 s,
   10 presses count. *)
let held_then_forever () =
  fake_daemon (fun () ->
      Effects.within_time ~limit_ms:1_000 (fun () ->
          press 5;
          Effects.outside_time_limit (fun () ->
              Effects.outside_time_limit (fun () -> press 10);
              press 10);
          press_forever ()))

(* [f] held raises, and the loop after it is still cut. *)
let held_raises () =
  fake_daemon (fun () ->
      Effects.within_time ~limit_ms:1_000 (fun () ->
          (try
             Effects.outside_time_limit (fun () ->
                 press 20;
                 raise Exit)
           with Exit -> ());
          press_forever ()))

let held_nested () =
  fake_daemon (fun () ->
      Effects.within_time ~limit_ms:1_000 (fun () ->
          Effects.within_time ~limit_ms:500 (fun () ->
              Effects.outside_time_limit (fun () -> press 20);
              "done")))

let is_count = equal_to ~printer:string_of_int
let is_ids = equal_to ~printer:(String.concat ",")
let test_cut_returns_none _ = assert_that (fst (cut ())) is_none

let test_cut_at_first_batch_past _ =
  assert_that (snd (cut ())).sent (is_count 10)

let test_cut_unsubscribes _ =
  assert_that (snd (cut ())).unsubscribed (is_ids [ "p" ])

let test_in_time_result _ =
  assert_that (fst (in_time ())) (is_some_and (equal_to ~printer:Fun.id "done"))

let test_in_time_one_batch _ = assert_that (snd (in_time ())).sent (is_count 1)

let test_outer_cut_not_taken_by_inner _ =
  assert_that (fst (nested ~outer:1_000 ~inner:5_000)) is_none

let test_outer_cut_at_its_limit _ =
  assert_that (snd (nested ~outer:1_000 ~inner:5_000)).sent (is_count 10)

let test_inner_cut_returns_to_outer _ =
  assert_that (fst (nested ~outer:5_000 ~inner:1_000)) (is_some_and is_none)

let test_held_not_counted _ =
  let result, seen = held_then_forever () in
  assert_that result is_none;
  assert_that seen.sent (is_count 30)

let test_held_released_on_raise _ =
  let result, seen = held_raises () in
  assert_that result is_none;
  assert_that seen.sent (is_count 30)

let test_held_under_both_limits _ =
  assert_that
    (fst (held_nested ()))
    (is_some_and (is_some_and (equal_to ~printer:Fun.id "done")))

let test_held_with_no_limit _ =
  assert_that (Effects.outside_time_limit (fun () -> 7)) (is_count 7)

let () =
  run_test_tt_main
    ("within_time"
    >::: [
           "a loop past the limit: None" >:: test_cut_returns_none;
           "a loop past the limit: cut at its first batch past it"
           >:: test_cut_at_first_batch_past;
           "a loop past the limit: its probes unsubscribed"
           >:: test_cut_unsubscribes;
           "in time: its result" >:: test_in_time_result;
           "in time: its one batch sent" >:: test_in_time_one_batch;
           "nested, the outer limit first: the outer call is cut"
           >:: test_outer_cut_not_taken_by_inner;
           "nested, the outer limit first: cut at the outer limit"
           >:: test_outer_cut_at_its_limit;
           "nested, the inner limit first: the inner call is cut, the outer \
            returns" >:: test_inner_cut_returns_to_outer;
           "held: its time does not count, the rest does"
           >:: test_held_not_counted;
           "held: a raise ends the hold" >:: test_held_released_on_raise;
           "held: no nested limit cuts it" >:: test_held_under_both_limits;
           "held, no limit around: its result" >:: test_held_with_no_limit;
         ])
