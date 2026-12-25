(* Menu_cursor.open_start_menu on a game whose START toggles the menu and whose
   picture runs late: the menu must be open in the game, not only on an old
   picture. *)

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

type opening = {
  result : (unit, cause) result;
  open_in_game : bool;
  starts : int;
}
[@@deriving test_matcher, show]

let frame_ms = 50
let text = equal_to ~printer:Fun.id
let is_bool = equal_to ~printer:string_of_bool

(* The game takes no START before [ready_ms] (the SURF animation); each picture
   shows [late_ms] after what it shows. [unread_ms] after an opening, one frame
   the reader cannot read. *)
let opened ?unread_ms ~ready_ms ~late_ms () =
  let is_open = ref false in
  let react screen (p : S.press) =
    if p.buttons = [ Wire.Start ] && p.at_ms >= ready_ms then (
      is_open := not !is_open;
      S.show screen ~at_ms:(p.at_ms + late_ms)
        (if !is_open then S.Start_menu 0 else S.Overworld);
      if !is_open then
        Option.iter
          (fun ms ->
            let at_ms = p.at_ms + late_ms + ms in
            S.show screen ~at_ms S.Overworld;
            S.show screen ~at_ms:(at_ms + frame_ms) (S.Start_menu 0))
          unread_ms)
  in
  let screen = S.create ~react () in
  let result =
    S.run screen (fun () -> Menu_input.run Menu_cursor.open_start_menu)
  in
  { result; open_in_game = !is_open; starts = List.length screen.S.presses }

let opens ?unread_ms name ~ready_ms ~late_ms ~starts =
  name >:: fun _ ->
  assert_that
    (opened ?unread_ms ~ready_ms ~late_ms ())
    (match_opening ~result:is_ok ~open_in_game:(is_bool true)
       ~starts:(equal_to ~printer:string_of_int starts))

let tests =
  [
    opens "one START when the menu shows in time" ~ready_ms:0 ~late_ms:300
      ~starts:1;
    opens "the last START's menu shows late" ~ready_ms:2000 ~late_ms:1300
      ~starts:3;
    opens "a menu the next START closed is opened again" ~ready_ms:0
      ~late_ms:1300 ~starts:3;
    opens "a frame that does not read is not a closed menu" ~unread_ms:400
      ~ready_ms:1000 ~late_ms:300 ~starts:2;
    opens "a menu all three STARTs toggled ends open" ~ready_ms:0 ~late_ms:2600
      ~starts:3;
    ( "no menu at all: no_start_menu" >:: fun _ ->
      assert_that
        (opened ~ready_ms:max_int ~late_ms:0 ())
        (match_opening
           ~result:
             (is_error_and_holds
                (match_cause ~code:(text "no_start_menu")
                   ~detail:(text "the Start menu did not show")
                   ~repeats:__))
           ~open_in_game:(is_bool false)
           ~starts:(equal_to ~printer:string_of_int 3)) );
  ]

let () = run_test_tt_main ("start_menu_opening" >::: tests)
