(* The teach action: its args (pure), and whole teaches on fake game steps that
   serve a scripted party and record each screen step taken. *)

open OUnit2
open Frlg_actions

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let request json = Result.get_ok (Teach_request.decode (obj json))

let blastoise =
  {
    Room_policy.slot = 1;
    species = "blastoise";
    level = None;
    moves = Some [ "surf"; "bite"; "blizzard"; "water-pulse" ];
  }

let oddish =
  {
    Room_policy.slot = 2;
    species = "oddish";
    level = None;
    moves = Some [ "absorb"; "poison-powder" ];
  }

let fake_game_steps ~party taken : Teach_move.game_steps =
  let note s = taken := !taken @ [ s ] in
  {
    read_party =
      (fun () ->
        note "read_party";
        party);
    open_tutor = (fun () -> note "open_tutor");
    open_tm_case = (fun move -> note ("open_tm_case " ^ move));
    choose_slot = (fun slot -> note (Printf.sprintf "choose_slot %d" slot));
    forget_move_row = (fun row -> note (Printf.sprintf "forget_row %d" row));
    return_to_overworld = (fun () -> note "return_to_overworld");
  }

(* The steps taken, or the failure's code. *)
let run ?(party = [ blastoise; oddish ]) json =
  let taken = ref [] in
  match
    Teach_move.teach ~log:ignore (fake_game_steps ~party taken) (request json)
  with
  | Ok () -> !taken
  | Error (c : Pokemon_engine.Failure.cause) -> !taken @ [ "error " ^ c.code ]

let steps = assert_equal ~printer:(String.concat "; ")

let teaches =
  [
    ( "an HM over a named move forgets its row" >:: fun _ ->
      steps
        [
          "read_party";
          "open_tm_case waterfall";
          "choose_slot 1";
          "forget_row 1";
          "return_to_overworld";
        ]
        (run
           {|{"item": "hm07", "move": "waterfall", "species": "blastoise",
              "forget": "bite"}|})
    );
    ( "a keep list forgets the one move outside it" >:: fun _ ->
      steps
        [
          "read_party";
          "open_tm_case waterfall";
          "choose_slot 1";
          "forget_row 2";
          "return_to_overworld";
        ]
        (run
           {|{"item": "hm07", "move": "waterfall", "slot": 1,
              "keep": ["surf", "bite", "water-pulse"]}|})
    );
    ( "a tutor to a member with room forgets nothing" >:: fun _ ->
      steps
        [ "read_party"; "open_tutor"; "choose_slot 2"; "return_to_overworld" ]
        (run {|{"item": "tutor", "move": "mega-drain", "slot": 2}|}) );
    ( "a member that knows the move is skipped" >:: fun _ ->
      steps [ "read_party" ]
        (run {|{"item": "hm03", "move": "surf", "slot": 1, "forget": "bite"}|})
    );
    ( "no move to forget refuses before any screen" >:: fun _ ->
      steps
        [ "read_party"; "error teach_refused" ]
        (run {|{"item": "hm07", "move": "waterfall", "forget": "tackle"}|}) );
    ( "a member not in the party fails" >:: fun _ ->
      steps
        [ "read_party"; "error no_member" ]
        (run {|{"item": "hm07", "move": "waterfall", "species": "lapras"}|}) );
  ]

let decoding =
  [
    ( "item and move are required" >:: fun _ ->
      assert_bool "no item"
        (Result.is_error (Teach_request.decode (obj {|{"move": "cut"}|}))) );
    ( "keep must be a list of strings" >:: fun _ ->
      assert_bool "keep"
        (Result.is_error
           (Teach_request.decode
              (obj {|{"item": "hm01", "move": "cut", "keep": [1]}|}))) );
  ]

let () = run_test_tt_main ("teach_move" >::: teaches @ decoding)
