(* Coin_top_up.fill over fake_game_steps: the clerk's 50s, then slot rounds
   down to 9,949 and the last 50, a winning spin's extra round, and the round
   limit. *)

open OUnit2
open Matchers
open Frlg_actions
module G = Game_corner

let strings = equal_to ~printer:(String.concat "; ")

(* [slot_results]: the Coin Case after each slot round, in order; a buy adds
   its coins. *)
let fake_game_steps ~held ~slot_results calls : Coin_top_up.game_steps =
  let coins = ref held and results = ref slot_results in
  let call s = calls := s :: !calls in
  {
    read_coins = (fun () -> !coins);
    buy =
      (fun ~before n ->
        call (Printf.sprintf "buy %d at %d" n before);
        coins := !coins + n);
    play_slots =
      (fun ~spins ->
        call (Printf.sprintf "spin %d" spins);
        match !results with
        | r :: rest ->
            coins := r;
            results := rest
        | [] -> coins := !coins - spins);
    log = ignore;
  }

let run ~held ?(slot_results = []) purchase =
  let calls = ref [] in
  let result =
    Coin_top_up.fill (fake_game_steps ~held ~slot_results calls) purchase
  in
  (List.rev !calls, result)

let held_ok = function Ok n -> n | Error _ -> -1

let test_to_9999_from_empty _ =
  let calls, result = run ~held:0 (G.Up_to 9999) in
  assert_that calls (strings [ "buy 9950 at 0"; "spin 1"; "buy 50 at 9949" ]);
  assert_that (held_ok result) (equal_to 9999)

let test_from_9960 _ =
  let calls, result = run ~held:9960 (G.Up_to 9999) in
  assert_that calls (strings [ "spin 11"; "buy 50 at 9949" ]);
  assert_that (held_ok result) (equal_to 9999)

let test_a_win_takes_another_round _ =
  let calls, result = run ~held:9950 ~slot_results:[ 9952 ] (G.Up_to 9999) in
  assert_that calls (strings [ "spin 1"; "spin 3"; "buy 50 at 9949" ]);
  assert_that (held_ok result) (equal_to 9999)

let test_reachable_by_50s_plays_no_slots _ =
  let calls, _ = run ~held:170 (G.Up_to 5600) in
  assert_that calls (strings [ "buy 5450 at 170" ])

let test_rounds_run_out _ =
  let _, result =
    run ~held:9950 ~slot_results:(List.init 6 (fun _ -> 9951)) (G.Up_to 9999)
  in
  match result with
  | Error { code; _ } -> assert_that code (equal_to "coins_slots_short")
  | Ok n -> assert_failure (Printf.sprintf "Ok %d" n)

let test_slot_spins _ =
  assert_that (Coin_top_up.slot_spins ~held:9950 9999) (equal_to 1);
  assert_that (Coin_top_up.slot_spins ~held:9949 9999) (equal_to 0);
  assert_that (Coin_top_up.slot_spins ~held:9930 9970) (equal_to 10)

(* Console B, 2026-12-20: 9,780 held. *)
let test_from_9780 _ =
  let calls, result = run ~held:9780 (G.Up_to 9999) in
  assert_that calls (strings [ "buy 200 at 9780"; "spin 31"; "buy 50 at 9949" ]);
  assert_that (held_ok result) (equal_to 9999)

(* No buy order needs fewer spins: lots keep the count mod 50. *)
let test_spins_are_fewest _ =
  for held = 0 to 9999 do
    let spins = Coin_top_up.slot_spins ~held 9999 in
    let can_reach s = (9999 - (held - s)) mod 50 = 0 in
    assert_bool (string_of_int held) (spins < 50 && can_reach spins);
    for s = 0 to spins - 1 do
      assert_bool (string_of_int held) (not (can_reach s))
    done
  done

let suite =
  "coin_top_up"
  >::: [
         "up to 9999 from none" >:: test_to_9999_from_empty;
         "up to 9999 from 9960" >:: test_from_9960;
         "a win takes another round" >:: test_a_win_takes_another_round;
         "reachable by 50s plays no slots"
         >:: test_reachable_by_50s_plays_no_slots;
         "the rounds run out" >:: test_rounds_run_out;
         "slot spins to 9949" >:: test_slot_spins;
         "up to 9999 from 9780" >:: test_from_9780;
         "spins are the fewest" >:: test_spins_are_fewest;
       ]

let () = run_test_tt_main suite
