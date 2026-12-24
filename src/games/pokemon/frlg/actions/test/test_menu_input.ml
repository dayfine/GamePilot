(* Menu_input.answer_no on a Scripted_screen read through FRLG's readers: B
   turns dialog pages and answers NO on the Yes/No box without pressing A, and
   fails with the caller's error code if no box shows at all, or if pages keep
   coming and no question shows within max_pages. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

let text = equal_to ~printer:Fun.id

let answer_no_with_page () =
  let answered = ref None in
  let react screen (p : S.press) =
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match (p.buttons, S.screen_at screen p.at_ms) with
    | [ Wire.A ], S.Overworld -> show 200 S.Dialog_arrow
    | [ Wire.B ], S.Dialog_arrow -> show 300 S.Question
    | [ Wire.B ], S.Question ->
        answered := Some "NO";
        show 100 S.Overworld
    | [ Wire.A ], S.Question -> answered := Some "YES"
    | _ -> ()
  in
  let screen = S.create ~react () in
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () ->
            Menu_input.press Wire.A;
            Menu_input.answer_no ~code:"no_question" "the offer"))
  in
  (result, !answered, screen.S.presses)

let answer_no_missing_question () =
  let screen = S.create () in
  S.run screen (fun () ->
      Menu_input.run (fun () ->
          Menu_input.answer_no ~code:"no_question" "the offer"))

(* Every B turns to another page: the failure, and the B presses before it. *)
let answer_no_endless_pages () =
  let react screen (p : S.press) =
    if p.buttons = [ Wire.B ] then
      S.show screen ~at_ms:(p.at_ms + 300) S.Dialog_arrow
  in
  let screen = S.create ~react () in
  S.show screen ~at_ms:0 S.Dialog_arrow;
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () ->
            Menu_input.answer_no ~code:"no_question" "the offer"))
  in
  (result, List.length screen.S.presses)

(* Bill on Cinnabar: he walks up for [walk_ms] with no box up, then says
   [pages] pages before his question. *)
let answer_no_after_walk ~walk_ms ~pages =
  let turned = ref 0 and answered = ref false in
  let react screen (p : S.press) =
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match (p.buttons, S.screen_at screen p.at_ms) with
    | [ Wire.A ], S.Overworld -> show walk_ms S.Dialog_arrow
    | [ Wire.B ], S.Dialog_arrow ->
        incr turned;
        show 100 S.Dialog;
        show 400 (if !turned = pages then S.Question else S.Dialog_arrow)
    | [ Wire.B ], S.Question ->
        answered := true;
        show 100 S.Overworld
    | _ -> ()
  in
  let screen = S.create ~react () in
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () ->
            Menu_input.press Wire.A;
            Menu_input.answer_no ~code:"no_question" "the offer"))
  in
  (result, !answered)

let tests =
  [
    ( "answer_no: the speaker's walk up counts as no page" >:: fun _ ->
      let result, answered = answer_no_after_walk ~walk_ms:7000 ~pages:7 in
      assert_that result is_ok;
      assert_that answered (equal_to ~printer:string_of_bool true) );
    ( "answer_no: turns page with B and answers NO on the Yes/No box"
    >:: fun _ ->
      let result, answered, presses = answer_no_with_page () in
      assert_that result is_ok;
      assert_that answered (is_some_and (text "NO"));
      let answer_presses = List.tl (List.rev presses) in
      assert_that
        (List.for_all
           (fun (p : S.press) -> p.buttons = [ Wire.B ])
           answer_presses)
        (equal_to ~printer:string_of_bool true) );
    ( "answer_no: fails with caller code when no question shows" >:: fun _ ->
      assert_that
        (answer_no_missing_question ())
        (is_error_and_holds
           (match_cause ~code:(text "no_question")
              ~detail:(text "the offer did not show")
              ~repeats:__)) );
    ( "answer_no: gives up after eight pages with no question" >:: fun _ ->
      let result, presses = answer_no_endless_pages () in
      assert_that result
        (is_error_and_holds
           (match_cause ~code:(text "no_question")
              ~detail:(text "the offer did not show")
              ~repeats:__));
      assert_that presses (equal_to ~printer:string_of_int 8) );
  ]

let () = run_test_tt_main ("menu_input" >::: tests)
