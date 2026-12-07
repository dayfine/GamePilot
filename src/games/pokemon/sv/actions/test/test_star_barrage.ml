(* Sv_actions.Star_barrage: the plan's script played step by step, a wait
   after each Let's Go, until the minimap goes; a camera turn that fails with
   the minimap gone ends it; a script played out with the minimap up fails.

   Fakes: [fake_game_steps] keeps the minimap up for [shown_reads] reads, then
   down; it records each step ("hold 2000", "face 90", "R", "wait 6000"). *)

open OUnit2
open Matchers
module SB = Sv_actions.Star_barrage
module Step = Sv_rules.Barrage_step

let fake_game_steps ?(face_fails = false) ~shown_reads () =
  let reads = ref 0 in
  let did = ref [] in
  let record s = did := s :: !did in
  let steps : SB.game_steps =
    {
      minimap_shown =
        (fun () ->
          incr reads;
          !reads <= shown_reads);
      face =
        (fun ~heading_deg ->
          record (Printf.sprintf "face %.0f" heading_deg);
          if face_fails then Error (Engine_run.Failure.cause "turn" "no N")
          else Ok ());
      walk_forward = (fun ~hold_ms -> record (Printf.sprintf "hold %d" hold_ms));
      lets_go = (fun () -> record "R");
      wait_ms = (fun ms -> record (Printf.sprintf "wait %d" ms));
      log = ignore;
    }
  in
  (steps, fun () -> List.rev !did)

let script = [ Step.Hold 2000; Step.Face 90.; Step.Lets_go ]

let run ?face_fails ~shown_reads ?(end_wait_ms = 2000) () =
  let steps, did = fake_game_steps ?face_fails ~shown_reads () in
  let res =
    SB.run steps ~steps:script ~lets_go_wait_ms:6000 ~end_wait_ms
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, did ())

let strings = equal_to ~printer:(String.concat "; ")
let first n l = List.filteri (fun i _ -> i < n) l
let after n l = List.filteri (fun i _ -> i >= n) l

(* Up for the start's check, the three steps' checks and one last-wait check,
   then gone. *)
let played () = run ~shown_reads:5 ()

let test_won_after_the_script _ =
  let res, _ = played () in
  assert_that res (is_ok_and_holds (equal_to ()))

let test_plays_each_step_in_order _ =
  let _, did = played () in
  assert_that (first 3 did) (strings [ "hold 2000"; "face 90"; "R" ])

let test_waits_after_lets_go _ =
  let _, did = played () in
  assert_that (List.nth did 3) (equal_to "wait 6000")

let test_last_wait_reads_every_second _ =
  let _, did = played () in
  assert_that (List.nth did 4) (equal_to "wait 1000")

let test_gone_takes_three_reads _ =
  let _, did = played () in
  assert_that (after 5 did) (strings [ "wait 250"; "wait 250" ])

let test_stops_when_the_minimap_goes _ =
  let res, did = run ~shown_reads:2 () in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that did (strings [ "hold 2000"; "wait 250"; "wait 250" ])

let test_a_failed_turn_with_no_minimap_wins _ =
  let res, did = run ~face_fails:true ~shown_reads:3 () in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that did (strings [ "hold 2000"; "face 90"; "wait 250"; "wait 250" ])

let test_a_failed_turn_with_the_minimap_fails _ =
  let res, _ = run ~face_fails:true ~shown_reads:100 () in
  assert_that res (is_error_and_holds (equal_to "turn"))

let test_one_read_without_the_minimap_is_not_gone _ =
  (* Up at the start, up, down once, up again: the barrage plays on. *)
  let steps, did = fake_game_steps ~shown_reads:100 () in
  let reads = ref 0 in
  let flicker =
    {
      steps with
      minimap_shown =
        (fun () ->
          incr reads;
          !reads <> 3);
    }
  in
  let res =
    SB.run flicker ~steps:script ~lets_go_wait_ms:6000 ~end_wait_ms:0
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "star_barrage_not_won"));
  assert_that (List.mem "R" (did ())) (equal_to true)

(* No minimap yet (the gate's cutscene): the barrage waits for it, a second at
   a time, rather than reading it as won. *)
let with_start_reads ~hidden =
  let steps, did = fake_game_steps ~shown_reads:100 () in
  let reads = ref 0 in
  let late =
    {
      steps with
      minimap_shown =
        (fun () ->
          incr reads;
          !reads > hidden);
    }
  in
  let res =
    SB.run late ~steps:script ~lets_go_wait_ms:6000 ~end_wait_ms:0
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, did ())

let test_waits_for_the_minimap_to_start _ =
  let res, did = with_start_reads ~hidden:2 in
  assert_that res (is_error_and_holds (equal_to "star_barrage_not_won"));
  assert_that (first 3 did) (strings [ "wait 1000"; "wait 1000"; "hold 2000" ])

let test_no_minimap_never_starts _ =
  let res, did = with_start_reads ~hidden:1000 in
  assert_that res (is_error_and_holds (equal_to "star_barrage_not_started"));
  assert_that (List.mem "hold 2000" did) (equal_to false)

let test_not_won_fails _ =
  let res, did = run ~shown_reads:100 () in
  assert_that res (is_error_and_holds (equal_to "star_barrage_not_won"));
  assert_that
    (List.filter (fun s -> s = "wait 1000") did)
    (strings [ "wait 1000"; "wait 1000" ])

let () =
  run_test_tt_main
    ("Sv_actions.Star_barrage"
    >::: [
           "a script played out is won when the minimap goes"
           >:: test_won_after_the_script;
           "plays each step in order" >:: test_plays_each_step_in_order;
           "waits after a Let's Go" >:: test_waits_after_lets_go;
           "the last wait reads every second"
           >:: test_last_wait_reads_every_second;
           "the minimap gone takes three reads" >:: test_gone_takes_three_reads;
           "stops as soon as the minimap goes"
           >:: test_stops_when_the_minimap_goes;
           "a failed camera turn with the minimap gone is the win"
           >:: test_a_failed_turn_with_no_minimap_wins;
           "a failed camera turn with the minimap up fails"
           >:: test_a_failed_turn_with_the_minimap_fails;
           "one read without the minimap is not the minimap gone"
           >:: test_one_read_without_the_minimap_is_not_gone;
           "a script and wait played out with the minimap up fail"
           >:: test_not_won_fails;
           "waits for the minimap to start"
           >:: test_waits_for_the_minimap_to_start;
           "no minimap never starts" >:: test_no_minimap_never_starts;
         ])
