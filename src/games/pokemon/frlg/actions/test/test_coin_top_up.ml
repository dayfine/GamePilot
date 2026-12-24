(* Coin_top_up.fill over fake_game_steps: the clerk's 50s, then slot batches
   down to 9,949 and the last 50, wins that pay back, and the spin limit. *)

open OUnit2
open Matchers
open Frlg_actions
module G = Game_corner

let strings = equal_to ~printer:(String.concat "; ")

(* [slot_results]: the Coin Case after each slot batch, in order; past them,
   each spin bets 1 and [pays n] (the spin's number from 1) is paid back. A buy
   adds its coins. *)
let fake_game_steps ~held ~slot_results ~pays calls : Coin_top_up.game_steps =
  let coins = ref held and results = ref slot_results and spun = ref 0 in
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
        | [] ->
            for _ = 1 to spins do
              incr spun;
              coins := !coins - 1 + pays !spun
            done);
    log = ignore;
  }

let run ~held ?(slot_results = []) ?(pays = fun _ -> 0) purchase =
  let calls = ref [] in
  let result =
    Coin_top_up.fill (fake_game_steps ~held ~slot_results ~pays calls) purchase
  in
  (List.rev !calls, result)

let held_ok = function Ok n -> n | Error _ -> -1

let test_to_9999_from_empty _ =
  let calls, result = run ~held:0 (G.Up_to 9999) in
  assert_that calls (strings [ "buy 9950 at 0"; "spin 1"; "buy 50 at 9949" ]);
  assert_that (held_ok result) (equal_to 9999)

let test_from_9960 _ =
  let calls, result = run ~held:9960 (G.Up_to 9999) in
  assert_that calls (strings [ "spin 10"; "spin 1"; "buy 50 at 9949" ]);
  assert_that (held_ok result) (equal_to 9999)

let test_a_win_takes_another_round _ =
  let calls, result = run ~held:9950 ~slot_results:[ 9952 ] (G.Up_to 9999) in
  assert_that calls (strings [ "spin 1"; "spin 3"; "buy 50 at 9949" ]);
  assert_that (held_ok result) (equal_to 9999)

let test_reachable_by_50s_plays_no_slots _ =
  let calls, _ = run ~held:170 (G.Up_to 5600) in
  assert_that calls (strings [ "buy 5450 at 170" ])

(* Console A, 2026-12-23: 200 coins were bought again and again until the money
   ran out. *)
let test_a_fixed_purchase_is_bought_once _ =
  let buys held =
    let calls, result = run ~held (G.Coins 200) in
    (calls, held_ok result)
  in
  assert_that (buys 0) (equal_to ([ "buy 200 at 0" ], 200));
  assert_that (buys 170) (equal_to ([ "buy 200 at 170" ], 370))

(* Every spin paid back: the spins run out. *)
let test_spins_run_out _ =
  let calls, result = run ~held:9990 ~pays:(fun _ -> 1) (G.Up_to 9999) in
  assert_that (List.length calls)
    (equal_to (Coin_top_up.max_spins / Coin_top_up.spin_batch));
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
  assert_that calls
    (strings
       [
         "buy 200 at 9780";
         "spin 10";
         "spin 10";
         "spin 10";
         "spin 1";
         "buy 50 at 9949";
       ]);
  assert_that (held_ok result) (equal_to 9999)

(* Console B, 2026-12-20: 31 spins from 9,980 left 9,967, as wins pay back.
   Here every third spin pays 2: the batches still close in on 9,949. *)
let test_wins_converge _ =
  let calls, result =
    run ~held:9780 ~pays:(fun n -> if n mod 3 = 0 then 2 else 0) (G.Up_to 9999)
  in
  assert_that (held_ok result) (equal_to 9999);
  assert_that (List.rev calls |> List.hd) (equal_to "buy 50 at 9949");
  List.iter
    (fun c ->
      Scanf.sscanf_opt c "spin %d" Fun.id
      |> Option.iter (fun n -> assert_bool c (n <= Coin_top_up.spin_batch)))
    calls

let test_batch_spins _ =
  assert_that (Coin_top_up.batch_spins ~held:9980 9999) (equal_to 10);
  assert_that (Coin_top_up.batch_spins ~held:9953 9999) (equal_to 4);
  assert_that (Coin_top_up.batch_spins ~held:9949 9999) (equal_to 0)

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
         "the spins run out" >:: test_spins_run_out;
         "wins still converge" >:: test_wins_converge;
         "batch spins" >:: test_batch_spins;
         "a fixed purchase is bought once"
         >:: test_a_fixed_purchase_is_bought_once;
         "slot spins to 9949" >:: test_slot_spins;
         "up to 9999 from 9780" >:: test_from_9780;
         "spins are the fewest" >:: test_spins_are_fewest;
       ]

let () = run_test_tt_main suite
