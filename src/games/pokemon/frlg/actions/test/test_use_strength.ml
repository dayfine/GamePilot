(* Use_strength on a scripted screen read through the FRLG readers
   (Scripted_screen): A on the boulder shows the question, A on it closes it,
   the field effect shows no box, then the message's two pages close with B. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

let effect_ms = 1500

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

(* [message]: whether a message follows the question (false: Strength was
   already on, its one box closed by the A). [boulder]: whether A shows any
   box. *)
let boulder ?(message = true) ?(boulder = true) () =
  let pages = ref 0 in
  fun screen (p : S.press) ->
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match (p.buttons, S.screen_at screen p.at_ms) with
    | [ Wire.A ], S.Overworld when boulder && !pages = 0 ->
        incr pages;
        show 200 S.Question
    | [ Wire.A ], S.Question ->
        show 100 S.Overworld;
        if message then show effect_ms S.Dialog
    | [ Wire.B ], S.Dialog ->
        incr pages;
        if !pages = 3 then show 100 S.Overworld
    | _ -> ()

type used = {
  result : (unit, Pokemon_engine.Failure.cause) result;
  screen : S.t;
  lines : string list;
}

let used react =
  let lines = ref [] in
  let screen = S.create ~react () in
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () ->
            Use_strength.use ~log:(fun l -> lines := l :: !lines) East))
  in
  { result; screen; lines = List.rev !lines }

let ends_on u = S.screen_name (S.screen_at u.screen u.screen.S.clock_ms)
let string = equal_to ~printer:Fun.id

module Ms = struct
  type t = int

  let compare = Int.compare
  let show = string_of_int
end

let tests =
  [
    ( "the question, the field effect, the message: back on the overworld"
    >:: fun _ ->
      let u = used (boulder ()) in
      assert_that u.result is_ok;
      assert_that (S.presses_text u.screen) (string "A x2, B x2");
      assert_that (ends_on u) (string "overworld") );
    ( "Strength on in about 2 s, the field effect's 1.5 s included" >:: fun _ ->
      let u = used (boulder ()) in
      assert_that u.screen.S.clock_ms (lt (module Ms) 2500) );
    ( "the message is closed with B, not A" >:: fun _ ->
      let u = used (boulder ()) in
      assert_that u.lines
        (elements_are
           [
             string "Boulder: Strength's question; A until it closes.";
             string "Boulder: Strength's message; B until it closes.";
           ]) );
    ( "Strength already on: one box, no message, the push goes on" >:: fun _ ->
      let u = used (boulder ~message:false ()) in
      assert_that u.result is_ok;
      assert_that u.lines
        (elements_are
           [
             string "Boulder: Strength's question; A until it closes.";
             string
               "Boulder: no message after the box: Strength was already on.";
           ]) );
    ( "no boulder: A shows nothing, boulder_push" >:: fun _ ->
      let u = used (boulder ~boulder:false ()) in
      assert_that u.result
        (is_error_and_holds
           (match_cause ~code:(string "boulder_push") ~detail:__ ~repeats:__))
    );
  ]

let () = run_test_tt_main ("use_strength" >::: tests)
