(* The talk_check action's decision on scripted pages: the first page showing
   an expected line passes and hands over to the settle; a box that closes, or
   runs past Talk_check.max_pages, with none fails as not_said. The fake game
   steps stand in for the console: [press_a] counts A presses, [read_page]
   hands out the scripted pages then reports no box, [finish] records that the
   talk settle ran. *)

open OUnit2
open Matchers
open Frlg_actions
module Lr = Frlg_text.Line_reading
module F = Pokemon_engine.Failure

let expected_line = "I was trying to find the gem"
let read text : Lr.reading = Read { text; score = 0.01 }
let blank : Lr.reading = No_match { best = None; score = 0.2 }
let other : Lr.reading = No_match { best = Some "x"; score = 0.12 }

type run = { presses : int; settled : bool; outcome : (unit, F.cause) result }

let run pages =
  let left = ref pages and presses = ref 0 and settled = ref false in
  let steps =
    {
      Talk_check.press_a = (fun () -> incr presses);
      read_page =
        (fun () ->
          match !left with
          | [] -> None
          | p :: rest ->
              left := rest;
              Some p);
      finish =
        (fun () ->
          settled := true;
          Ok ());
    }
  in
  let outcome = Talk_check.check steps ~log:ignore ~expect:[ expected_line ] in
  { presses = !presses; settled = !settled; outcome }

let code r = Result.map_error (fun (c : F.cause) -> c.code) r.outcome
let detail r = Result.map_error (fun (c : F.cause) -> c.detail) r.outcome
let first_page = lazy (run [ [ read expected_line; blank ] ])

let third_page =
  lazy
    (run [ [ other; other ]; [ other; blank ]; [ other; read expected_line ] ])

let box_closes = lazy (run [ [ other; other ]; [ other; blank ] ])
let no_box = lazy (run [])

let endless =
  lazy (run (List.init (Talk_check.max_pages + 4) (fun _ -> [ other; blank ])))

let int = equal_to ~printer:string_of_int
let bool = equal_to ~printer:string_of_bool

let suite =
  "talk_check"
  >::: [
         ( "the first page: passes" >:: fun _ ->
           assert_that (Lazy.force first_page).outcome is_ok );
         ( "the first page: A once, to talk" >:: fun _ ->
           assert_that (Lazy.force first_page).presses (int 1) );
         ( "the first page: the settle runs" >:: fun _ ->
           assert_that (Lazy.force first_page).settled (bool true) );
         ( "the third page's second line: passes" >:: fun _ ->
           assert_that (Lazy.force third_page).outcome is_ok );
         ( "the third page's second line: A to talk and to turn two pages"
         >:: fun _ -> assert_that (Lazy.force third_page).presses (int 3) );
         ( "the box closes first: not_said" >:: fun _ ->
           assert_that
             (code (Lazy.force box_closes))
             (is_error_and_holds (equal_to "not_said")) );
         ( "the box closes first: the settle does not run" >:: fun _ ->
           assert_that (Lazy.force box_closes).settled (bool false) );
         ( "the box closes first: names the pages read" >:: fun _ ->
           assert_that
             (detail (Lazy.force box_closes))
             (is_error_and_holds (contains_substring "2 page(s) read")) );
         ( "the box closes first: names the line expected" >:: fun _ ->
           assert_that
             (detail (Lazy.force box_closes))
             (is_error_and_holds
                (contains_substring "\"I was trying to find the gem\"")) );
         ( "the box closes first: each page's best score" >:: fun _ ->
           assert_that
             (detail (Lazy.force box_closes))
             (is_error_and_holds
                (contains_substring "best score: 0.120, 0.120")) );
         ( "no box: not_said" >:: fun _ ->
           assert_that
             (code (Lazy.force no_box))
             (is_error_and_holds (equal_to "not_said")) );
         ( "no box: says no text box showed" >:: fun _ ->
           assert_that
             (detail (Lazy.force no_box))
             (is_error_and_holds (contains_substring "no text box after A")) );
         ( "pages without end: not_said" >:: fun _ ->
           assert_that
             (code (Lazy.force endless))
             (is_error_and_holds (equal_to "not_said")) );
         ( "pages without end: stops after max_pages" >:: fun _ ->
           assert_that (Lazy.force endless).presses
             (int (Talk_check.max_pages + 1)) );
       ]

let () = run_test_tt_main suite
