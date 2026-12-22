(* Daycare_take: argument decoding (species, row 1|2, last), take-back over
   fake_game_steps (party read, take, party read), and the live take_back button
   flows on a Scripted_screen modeling the Day Care lady's two-Pokémon list
   (row 1 and row 2) and one-Pokémon (last) dialogs. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

type args = Daycare_take.args = { species : string; row : int; last : bool }
[@@deriving test_matcher, show]

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

let text = equal_to ~printer:Fun.id
let strings = equal_to ~printer:[%show: string list]
let decode json = Daycare_take.decode (Yojson.Safe.Util.to_assoc json)

(* Fake game_steps: returns [reads] in order and records each call. *)
let fake_game_steps ~reads calls =
  let left = ref reads in
  let call s = calls := s :: !calls in
  let steps : Daycare_take.game_steps =
    {
      read_party =
        (fun () ->
          call "read";
          match !left with
          | r :: rest ->
              left := rest;
              r
          | [] -> []);
      take_back = (fun () -> call "take");
    }
  in
  steps

let run_take ~reads species =
  let calls = ref [] in
  let result = Daycare_take.take (fake_game_steps ~reads calls) species in
  (List.rev !calls, result)

type two_mon_stage = Start | Return_question | List_menu | Fee_question | Done

(* Scripted Day Care lady with two Pokémon raised: A starts her dialog, YES to
   return shows ShowDaycareLevelMenu (which reads as Dialog; cursor starts on
   row 1 and Down moves to row 2), A picks that row and asks the fee, YES pays
   and returns to the overworld. The first [dropped] As on the overworld start
   no talk, as the one right after a menu closes on console. *)
let run_two_mon ?(dropped = 0) ~row () =
  let stage = ref Start
  and to_drop = ref dropped
  and cursor = ref 1
  and list_ready_at = ref max_int
  and picked = ref None
  and paid = ref false
  and logs = ref [] in
  let react screen (p : S.press) =
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match (!stage, p.buttons, S.screen_at screen p.at_ms) with
    | Start, [ Wire.A ], S.Overworld when !to_drop > 0 -> decr to_drop
    | Start, [ Wire.A ], S.Overworld ->
        stage := Return_question;
        show 200 S.Dialog_arrow
    | Return_question, [ Wire.A ], S.Dialog_arrow -> show 300 S.Question
    | Return_question, [ Wire.A ], S.Question ->
        stage := List_menu;
        list_ready_at := p.at_ms + 500;
        show 100 S.Dialog
    | List_menu, [ Wire.Down ], _ when p.at_ms >= !list_ready_at -> cursor := 2
    | List_menu, [ Wire.A ], _ when p.at_ms >= !list_ready_at ->
        picked := Some !cursor;
        stage := Fee_question;
        show 300 S.Question
    | Fee_question, [ Wire.A ], S.Question ->
        paid := true;
        stage := Done;
        show 100 S.Dialog;
        show 1600 S.Overworld
    | _ -> ()
  in
  let log s = logs := s :: !logs in
  let result =
    S.run (S.create ~react ()) (fun () ->
        Menu_input.run (Daycare_take.take_back ~log ~row ~last:false))
  in
  (result, !picked, !paid, List.rev !logs)

type one_mon_stage =
  | One_start
  | Raise_another
  | One_return
  | One_fee
  | One_done

(* Scripted Day Care lady with one Pokémon raised (pret OneMonInDaycare): asks
   to raise another (NO), asks to return (YES), optionally asks the fee (YES),
   then returns to the overworld. *)
let run_one_mon ~fee_shown =
  let stage = ref One_start
  and raise_answer = ref None
  and return_answer = ref None
  and paid = ref false in
  let react screen (p : S.press) =
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match (!stage, p.buttons, S.screen_at screen p.at_ms) with
    | One_start, [ Wire.A ], S.Overworld ->
        stage := Raise_another;
        show 200 S.Dialog_arrow
    | Raise_another, [ Wire.B ], S.Dialog_arrow -> show 300 S.Question
    | Raise_another, [ Wire.B ], S.Question ->
        raise_answer := Some "NO";
        stage := One_return;
        show 300 S.Question
    | One_return, [ Wire.A ], S.Question ->
        return_answer := Some "YES";
        if fee_shown then (
          stage := One_fee;
          show 300 S.Question)
        else (
          stage := One_done;
          show 100 S.Dialog;
          show 1600 S.Overworld)
    | One_fee, [ Wire.A ], S.Question ->
        paid := true;
        stage := One_done;
        show 100 S.Dialog;
        show 1600 S.Overworld
    | _ -> ()
  in
  let result =
    S.run (S.create ~react ()) (fun () ->
        Menu_input.run (Daycare_take.take_back ~log:ignore ~row:1 ~last:true))
  in
  (result, !raise_answer, !return_answer, !paid)

let six = [ "a"; "b"; "c"; "d"; "e"; "f" ]

let decode_tests =
  [
    ( "decode: defaults row to 1 and last to false" >:: fun _ ->
      assert_that
        (decode (`Assoc [ ("species", `String "Blastoise") ]))
        (is_ok_and_holds
           (match_args ~species:(text "blastoise")
              ~row:(equal_to ~printer:string_of_int 1)
              ~last:(equal_to ~printer:string_of_bool false))) );
    ( "decode: explicit row 1" >:: fun _ ->
      assert_that
        (decode (`Assoc [ ("species", `String "blastoise"); ("row", `Int 1) ]))
        (is_ok_and_holds
           (match_args ~species:(text "blastoise")
              ~row:(equal_to ~printer:string_of_int 1)
              ~last:(equal_to ~printer:string_of_bool false))) );
    ( "decode: row 2" >:: fun _ ->
      assert_that
        (decode (`Assoc [ ("species", `String "Scyther"); ("row", `Int 2) ]))
        (is_ok_and_holds
           (match_args ~species:(text "scyther")
              ~row:(equal_to ~printer:string_of_int 2)
              ~last:(equal_to ~printer:string_of_bool false))) );
    ( "decode: last true defaults row to 1" >:: fun _ ->
      assert_that
        (decode
           (`Assoc [ ("species", `String "scyther"); ("last", `Bool true) ]))
        (is_ok_and_holds
           (match_args ~species:(text "scyther")
              ~row:(equal_to ~printer:string_of_int 1)
              ~last:(equal_to ~printer:string_of_bool true))) );
    ( "decode: rejects row 0" >:: fun _ ->
      assert_that
        (decode (`Assoc [ ("species", `String "scyther"); ("row", `Int 0) ]))
        (is_error_and_holds (text "daycare_take.row must be 1 or 2")) );
    ( "decode: rejects row 3" >:: fun _ ->
      assert_that
        (decode (`Assoc [ ("species", `String "scyther"); ("row", `Int 3) ]))
        (is_error_and_holds (text "daycare_take.row must be 1 or 2")) );
    ( "decode: rejects last true with row 2" >:: fun _ ->
      assert_that
        (decode
           (`Assoc
              [
                ("species", `String "scyther");
                ("row", `Int 2);
                ("last", `Bool true);
              ]))
        (is_error_and_holds
           (text
              "daycare_take: \"last\": true has no list, so \"row\" cannot be 2"))
    );
    ( "decode: missing species" >:: fun _ ->
      assert_that
        (decode (`Assoc []))
        (is_error_and_holds (text "daycare_take.species is missing.")) );
  ]

let take_tests =
  [
    ( "take: reads party, takes back, reads party again" >:: fun _ ->
      let calls, result =
        run_take
          ~reads:
            [ [ "pidgeotto"; "ditto" ]; [ "pidgeotto"; "ditto"; "blastoise" ] ]
          "blastoise"
      in
      assert_that calls (strings [ "read"; "take"; "read" ]);
      assert_that result
        (is_ok_and_holds (strings [ "pidgeotto"; "ditto"; "blastoise" ])) );
    ( "take: member missing after take fails as daycare_not_taken" >:: fun _ ->
      let calls, result =
        run_take
          ~reads:[ [ "pidgeotto" ]; [ "pidgeotto"; "ditto" ] ]
          "blastoise"
      in
      assert_that calls (strings [ "read"; "take"; "read" ]);
      assert_that result
        (is_error_and_holds
           (match_cause ~code:(text "daycare_not_taken") ~detail:__ ~repeats:__))
    );
    ( "take: full party fails as daycare_party_full without taking" >:: fun _ ->
      let calls, result = run_take ~reads:[ six ] "ditto" in
      assert_that calls (strings [ "read" ]);
      assert_that result
        (is_error_and_holds
           (match_cause
              ~code:(text "daycare_party_full")
              ~detail:__ ~repeats:__)) );
  ]

let live_tests =
  [
    ( "take_back row 1 picks first row without pressing Down" >:: fun _ ->
      let result, picked, paid, logs = run_two_mon ~row:1 () in
      assert_that result is_ok;
      assert_that picked (is_some_and (equal_to ~printer:string_of_int 1));
      assert_that paid (equal_to ~printer:string_of_bool true);
      assert_that (List.hd logs) (text "Day Care: take back row 1 on her list.")
    );
    ( "take_back row 2 presses Down to pick second row" >:: fun _ ->
      let result, picked, paid, logs = run_two_mon ~row:2 () in
      assert_that result is_ok;
      assert_that picked (is_some_and (equal_to ~printer:string_of_int 2));
      assert_that paid (equal_to ~printer:string_of_bool true);
      assert_that (List.hd logs) (text "Day Care: take back row 2 on her list.")
    );
    ( "take_back presses A again when the first starts no talk" >:: fun _ ->
      let result, picked, paid, _ = run_two_mon ~dropped:1 ~row:1 () in
      assert_that result is_ok;
      assert_that picked (is_some_and (equal_to ~printer:string_of_int 1));
      assert_that paid (equal_to ~printer:string_of_bool true) );
    ( "take_back fails when no A starts her talk" >:: fun _ ->
      let result, picked, _, _ = run_two_mon ~dropped:max_int ~row:1 () in
      assert_that result
        (is_error_and_holds
           (match_cause
              ~code:(text "daycare_no_talk")
              ~detail:__ ~repeats:__));
      assert_that picked is_none );
    ( "take_back last answers NO to raise-another, YES to return and fee"
    >:: fun _ ->
      let result, raise_answer, return_answer, paid =
        run_one_mon ~fee_shown:true
      in
      assert_that result is_ok;
      assert_that raise_answer (is_some_and (text "NO"));
      assert_that return_answer (is_some_and (text "YES"));
      assert_that paid (equal_to ~printer:string_of_bool true) );
    ( "take_back last succeeds when fee prompt is already skipped" >:: fun _ ->
      let result, raise_answer, return_answer, paid =
        run_one_mon ~fee_shown:false
      in
      assert_that result is_ok;
      assert_that raise_answer (is_some_and (text "NO"));
      assert_that return_answer (is_some_and (text "YES"));
      assert_that paid (equal_to ~printer:string_of_bool false) );
  ]

let () =
  run_test_tt_main ("daycare_take" >::: decode_tests @ take_tests @ live_tests)
