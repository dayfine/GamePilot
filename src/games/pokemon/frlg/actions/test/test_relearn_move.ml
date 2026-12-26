(* The relearn_move action's decision on a scripted Move Maniac: a list with an
   arrow, and a member whose moves change only when a known move is given up for
   the line that was chosen. The list is Venusaur's in pret's order (its
   level-up learnset without the moves it knows). *)

open OUnit2
open Matchers
open Frlg_actions
module F = Pokemon_engine.Failure

let known = [ "strength"; "razor-leaf"; "leech-seed"; "cut" ]

let venusaur_list =
  Relearn_move.
    [
      Move "tackle";
      Move "growl";
      Move "vine-whip";
      Move "poison-powder";
      Move "sleep-powder";
      Move "sweet-scent";
      Cancel;
    ]

type game = {
  mutable moves : string list;
  mutable arrow : int;
  mutable chosen : string option;
  mutable talks : int;
  mutable summaries : int;
}

type maniac = {
  lines : Relearn_move.list_line list;
  teaches : bool;  (** whether the chosen move is learned in the end *)
  unread_summary : int option;  (** which read of the moves fails, from 1 *)
}

let take_choice maniac game row =
  match game.chosen with
  | Some move when maniac.teaches ->
      game.moves <-
        List.mapi (fun i old -> if i = row then move else old) game.moves
  | Some _ | None -> ()

let line_at maniac game = List.nth maniac.lines game.arrow

let choose maniac game =
  match line_at maniac game with
  | Relearn_move.Move m -> game.chosen <- Some m
  | Cancel | Unread -> ()

let read_moves maniac game =
  game.summaries <- game.summaries + 1;
  if maniac.unread_summary = Some game.summaries then None else Some game.moves

let fake_game_steps maniac game : Relearn_move.game_steps =
  {
    known_moves = (fun () -> read_moves maniac game);
    open_list = (fun () -> game.talks <- game.talks + 1);
    line_at_arrow = (fun () -> line_at maniac game);
    arrow_down = (fun () -> game.arrow <- game.arrow + 1);
    choose_line = (fun () -> choose maniac game);
    forget_row = take_choice maniac game;
  }

type run = { game : game; outcome : (unit, F.cause) result }

let run ?(moves = known) ?(lines = venusaur_list) ?(teaches = true)
    ?(forget = "leech-seed") ?unread_summary move =
  let game = { moves; arrow = 0; chosen = None; talks = 0; summaries = 0 } in
  let steps = fake_game_steps { lines; teaches; unread_summary } game in
  let outcome =
    Relearn_move.relearn steps ~log:ignore { slot = 1; move; forget }
  in
  { game; outcome }

let code r = Result.map_error (fun (c : F.cause) -> c.code) r.outcome
let detail r = Result.map_error (fun (c : F.cause) -> c.detail) r.outcome
let int = equal_to ~printer:string_of_int
let moves = equal_to ~printer:(String.concat ", ")
let chosen = equal_to ~printer:(Option.value ~default:"no line")

let fails_as expected r =
  assert_that (code r) (is_error_and_holds (equal_to expected))

let taught = lazy (run "sleep-powder")
let endless = List.init 40 (fun _ -> Relearn_move.Move "tackle")

let learning_tests =
  [
    ( "the move is in the list: passes" >:: fun _ ->
      assert_that (Lazy.force taught).outcome is_ok );
    ( "the move is in the list: it takes the named move's row" >:: fun _ ->
      assert_that (Lazy.force taught).game.moves
        (moves [ "strength"; "razor-leaf"; "sleep-powder"; "cut" ]) );
    ("already known: passes" >:: fun _ -> assert_that (run "cut").outcome is_ok);
    ( "already known: no talk" >:: fun _ ->
      assert_that (run "cut").game.talks (int 0) );
    ( "the summary shows the old moves after it: not_relearned" >:: fun _ ->
      fails_as "not_relearned" (run ~teaches:false "sleep-powder") );
  ]

let refusal_tests =
  [
    ( "the move to forget is not known: refused" >:: fun _ ->
      fails_as "relearn_refused" (run ~forget:"tackle" "sleep-powder") );
    ( "the move to forget is not known: no talk" >:: fun _ ->
      assert_that (run ~forget:"tackle" "sleep-powder").game.talks (int 0) );
    ( "a free move slot: refused" >:: fun _ ->
      fails_as "relearn_refused"
        (run ~moves:[ "leech-seed"; "cut" ] "sleep-powder") );
  ]

let unread_tests =
  [
    ( "the moves do not read before the talk: no_summary" >:: fun _ ->
      fails_as "no_summary" (run ~unread_summary:1 "sleep-powder") );
    ( "the moves do not read before the talk: no talk" >:: fun _ ->
      assert_that (run ~unread_summary:1 "sleep-powder").game.talks (int 0) );
    ( "the moves do not read after it: no_summary" >:: fun _ ->
      fails_as "no_summary" (run ~unread_summary:2 "sleep-powder") );
  ]

let list_tests =
  [
    ( "CANCEL reached: not_in_list" >:: fun _ ->
      fails_as "not_in_list" (run "growth") );
    ( "CANCEL reached: no line chosen" >:: fun _ ->
      assert_that (run "growth").game.chosen (chosen None) );
    ( "CANCEL reached: names the moves seen" >:: fun _ ->
      assert_that
        (detail (run "growth"))
        (is_error_and_holds (contains_substring "tackle, growl, vine-whip")) );
    ( "a line does not read: list_unread" >:: fun _ ->
      fails_as "list_unread"
        (run
           ~lines:[ Move "tackle"; Unread; Move "sleep-powder" ]
           "sleep-powder") );
    ( "a line does not read: no line chosen" >:: fun _ ->
      assert_that
        (run ~lines:[ Move "tackle"; Unread ] "sleep-powder").game.chosen
        (chosen None) );
    ( "a list without end: stops after max_lines" >:: fun _ ->
      assert_that (run ~lines:endless "sleep-powder").game.arrow
        (int Relearn_move.max_lines) );
  ]

let () =
  run_test_tt_main
    ("relearn_move"
    >::: learning_tests @ refusal_tests @ unread_tests @ list_tests)
