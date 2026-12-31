(* Sid_finder: the name screen's blind presses (the fork's, the timed A's
   release from the target) and the run's order of steps on fake game_steps,
   each a recorded word; the options and args it decodes. *)

open OUnit2
open Matchers
open Frlg_actions

let is_steps s = equal_to ~printer:(String.concat ", ") s
let int = equal_to ~printer:string_of_int

(* Each press as "<button> <hold>/<release>". *)
let press_text = function
  | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
      Printf.sprintf "%s %d/%d"
        (String.concat "+" (List.map Wire.string_of_button buttons))
        hold_ms cooldown_ms
  | Wire.Wait { wait_ms } -> Printf.sprintf "wait %d" wait_ms

let plan : Sid_finder.plan =
  { target_advances = 3001; candidates = 5; record_ids = false }

(* Fake steps: the card shows on try [card_on] (never when 0); [tid] read. *)
let fake ~black ~card_on ~tid =
  let calls = ref [] and tries = ref 0 in
  let call name = calls := name :: !calls in
  let steps : Sid_finder.game_steps =
    {
      submit = (fun c -> call (Printf.sprintf "submit %d" (List.length c)));
      intro_ended =
        (fun () ->
          call "intro";
          black);
      open_trainer_card =
        (fun () ->
          incr tries;
          call "card";
          !tries = card_on);
      back_out = (fun () -> call "B");
      read_tid =
        (fun () ->
          call "tid";
          tid);
      close_card = (fun () -> call "close");
      log = ignore;
    }
  in
  (steps, fun () -> List.rev !calls)

let run ?(black = true) ?(card_on = 1) ?(tid = Some 15287) () =
  let steps, calls = fake ~black ~card_on ~tid in
  let end_ = Sid_finder.run steps plan in
  (end_, calls ())

let code end_ = Option.value ~default:"-" (Sid_finder.failure_code end_)

let press_tests =
  [
    ( "the fork's presses, the timed A released 7216 ms for 3001" >:: fun _ ->
      assert_that
        (List.map press_text
           (Sid_finder.name_screen_presses ~target_advances:3001))
        (is_steps
           [
             "Start 200/300";
             "A 200/1800";
             "A 200/2300";
             "A 200/1050";
             "A 200/1550";
             "Down 200/300";
             "A 200/1050";
             "A 200/1550";
             "A 200/2300";
             "A 200/7216";
             "A 200/0";
           ]) );
  ]

let run_tests =
  [
    ( "a read TID lists the five SIDs and closes the card" >:: fun _ ->
      let end_, calls = run () in
      assert_that calls
        (is_steps [ "submit 11"; "intro"; "card"; "tid"; "close" ]);
      assert_that
        (match end_ with
        | Listed (tid, candidates) -> Some (tid, List.length candidates)
        | _ -> None)
        (equal_to
           ~printer:(function
             | Some (t, n) -> Printf.sprintf "Some (%d, %d)" t n
             | None -> "None")
           (Some (15287, 5))) );
    ( "no black screen: nothing opened" >:: fun _ ->
      let end_, calls = run ~black:false () in
      assert_that calls (is_steps [ "submit 11"; "intro" ]);
      assert_that (code end_) (equal_to ~printer:Fun.id "sid_no_black_screen")
    );
    ( "the card on the third try: B after each miss" >:: fun _ ->
      let _, calls = run ~card_on:3 () in
      assert_that calls
        (is_steps
           [
             "submit 11";
             "intro";
             "card";
             "B";
             "card";
             "B";
             "card";
             "tid";
             "close";
           ]) );
    ( "five failed tries: no card" >:: fun _ ->
      let end_, calls = run ~card_on:0 () in
      assert_that
        (List.length (List.filter (( = ) "card") calls))
        (int Sid_finder.card_attempts);
      assert_that (code end_) (equal_to ~printer:Fun.id "sid_no_trainer_card")
    );
    ( "an unread TID leaves the card open" >:: fun _ ->
      let end_, calls = run ~tid:None () in
      assert_that calls (is_steps [ "submit 11"; "intro"; "card"; "tid" ]);
      assert_that (code end_) (equal_to ~printer:Fun.id "sid_tid_unread") );
  ]

let decoded options args =
  Sid_finder.decode
    ~options:(Result.get_ok (Run_options.check Sid_finder.declared options))
    args

let target = Result.map (fun (p : Sid_finder.plan) -> p.target_advances)

let is_target n =
  equal_to
    ~printer:(function Ok n -> string_of_int n | Error e -> "Error " ^ e)
    (Ok n)

let decode_tests =
  [
    ( "the option's target over the plan's" >:: fun _ ->
      assert_that
        (target
           (decoded
              [ ("target_advances", "4001") ]
              [ ("target_advances", `Int 3001) ]))
        (is_target 4001) );
    ( "no option given: the declared default, over the plan's" >:: fun _ ->
      assert_that
        (target (decoded [] [ ("target_advances", `Int 5001) ]))
        (is_target 3001) );
    ( "an even target is refused" >:: fun _ ->
      assert_that
        (Result.is_error
           (Sid_finder.decode ~options:Run_options.none
              [ ("target_advances", `Int 3000) ]))
        (equal_to ~printer:string_of_bool true) );
    ( "no run options: the plan's target" >:: fun _ ->
      assert_that
        (target
           (Sid_finder.decode ~options:Run_options.none
              [ ("target_advances", `Int 5001) ]))
        (is_target 5001) );
    ( "valid --options candidates overrides the plan" >:: fun _ ->
      let options = Run_options.set Run_options.none "candidates" "9" in
      assert_that
        (Result.map
           (fun (p : Sid_finder.plan) -> p.candidates)
           (Sid_finder.decode ~options [ ("candidates", `Int 3) ]))
        (is_ok_and_holds (int 9)) );
    ( "out-of-range --options target_advances is refused, not fallen back"
    >:: fun _ ->
      let options = Run_options.set Run_options.none "target_advances" "100" in
      assert_that
        (Sid_finder.decode ~options [ ("target_advances", `Int 5001) ])
        (is_error_and_holds (contains_substring "target_advances is 100")) );
    ( "non-integer --options target_advances is refused, not fallen back"
    >:: fun _ ->
      let options = Run_options.set Run_options.none "target_advances" "abc" in
      assert_that
        (Sid_finder.decode ~options [ ("target_advances", `Int 5001) ])
        (is_error_and_holds
           (contains_substring "target_advances is \"abc\", not an integer")) );
    ( "out-of-range --options candidates is refused, not fallen back"
    >:: fun _ ->
      let options = Run_options.set Run_options.none "candidates" "99" in
      assert_that
        (Sid_finder.decode ~options [ ("candidates", `Int 5) ])
        (is_error_and_holds (contains_substring "candidates is 99")) );
    ( "non-integer --options candidates is refused, not fallen back" >:: fun _ ->
      let options = Run_options.set Run_options.none "candidates" "xyz" in
      assert_that
        (Sid_finder.decode ~options [ ("candidates", `Int 5) ])
        (is_error_and_holds
           (contains_substring "candidates is \"xyz\", not an integer")) );
  ]

let record_ids args =
  Result.map (fun (p : Sid_finder.plan) -> p.record_ids) (decoded [] args)

let is_flag b =
  equal_to
    ~printer:(function Ok b -> string_of_bool b | Error e -> "Error " ^ e)
    (Ok b)

let sid_at n =
  Option.fold ~none:"-" ~some:string_of_int
    (Sid_finder.target_sid
       { plan with target_advances = n }
       (Frlg_rng.Sid_candidates.candidates ~tid:15287 ~target_advances:n
          ~count:5))

let expected_sid n =
  let centre =
    List.find
      (fun (c : Frlg_rng.Sid_candidates.candidate) -> c.advance = n)
      (Frlg_rng.Sid_candidates.candidates ~tid:15287 ~target_advances:n ~count:1)
  in
  string_of_int centre.sid

let record_tests =
  [
    ( "record_ids: off unless the plan asks" >:: fun _ ->
      assert_that (record_ids []) (is_flag false) );
    ( "record_ids: the plan's arg" >:: fun _ ->
      assert_that (record_ids [ ("record_ids", `Bool true) ]) (is_flag true) );
    ( "the kept SID is the target advance's, of the five listed" >:: fun _ ->
      assert_that (sid_at 3001) (equal_to ~printer:Fun.id (expected_sid 3001))
    );
    ( "no SID kept when the target is not listed" >:: fun _ ->
      assert_that
        (Option.is_none (Sid_finder.target_sid plan []))
        (equal_to ~printer:string_of_bool true) );
  ]

let () =
  run_test_tt_main
    ("sid_finder" >::: press_tests @ run_tests @ decode_tests @ record_tests)
