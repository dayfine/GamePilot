(* Sv_actions.Tutorial_save, the checkpoint's end save, on the screens it read
   on console A (fixtures/tutorial-save.probes.jsonl, each frame the probes the
   live save held, cut from the run's wire.jsonl):

   - slope-*: 11.03's Snow Slope Run, 2026-12-11 testing-12. The talk after the
     race cut from a close-up to the overworld; one frame (seq 5069,
     slope-flash-overworld) read as the overworld between the two, so
     after_run stopped there, and the staffer's "Congratulations on completing
     the test!" (slope-staff-congrats-dialog) was up for the whole save: X
     does nothing under a talk, and the save failed after 10 presses. One B
     closed it (slope-top-overworld).
   - grusha-*: 11.04's end save, testing-1, that worked: the main menu, the
     save's Yes/No and its saved message.

   The fake game moves between those screens on the buttons pressed; its clock
   is the waits and presses sent. *)

open OUnit2
open Matchers
module S = Sv_actions.Tutorial_save

let frames =
  Image_probe_fixtures.read_image_probes "fixtures/tutorial-save.probes.jsonl"

let screen name : S.screen =
  match List.assoc_opt name frames with
  | Some probes ->
      Sv_actions.Live_tutorial_save.screen_of { seq = 1; t_ms = 0.; probes }
  | None -> assert_failure ("no fixture frame " ^ name)

type state = Talk | Overworld | Menu | Prompt | Saved_message | Saved_menu

let frame_of = function
  | Talk -> "slope-staff-congrats-dialog"
  | Overworld -> "slope-top-overworld"
  | Menu | Saved_menu -> "grusha-main-menu"
  | Prompt -> "grusha-save-prompt"
  | Saved_message -> "grusha-saved-message"

(* What the game does on a button: X only opens the menu from the overworld,
   B closes the talk. *)
let next state (b : Wire.button) =
  match (state, b) with
  | Talk, B -> Overworld
  | Overworld, X -> Menu
  | Menu, R -> Prompt
  | Prompt, A -> Saved_message
  | Saved_message, B -> Saved_menu
  | Saved_menu, B -> Overworld
  | s, _ -> s

type game = { mutable state : state; mutable clock : float; pressed : Buffer.t }

let send game (c : Wire.command) =
  match c with
  | Wait { wait_ms } -> game.clock <- game.clock +. float_of_int wait_ms
  | Press { buttons; hold_ms; cooldown_ms; _ } ->
      game.clock <- game.clock +. float_of_int (hold_ms + cooldown_ms);
      List.iter
        (fun b ->
          Buffer.add_string game.pressed (Wire.string_of_button b);
          game.state <- next game.state b)
        buttons

let fake_game_steps game : S.game_steps =
  {
    read_screen = (fun () -> screen (frame_of game.state));
    submit = List.iter (send game);
    now = (fun () -> game.clock);
    log = ignore;
  }

let save_from state =
  let game = { state; clock = 0.; pressed = Buffer.create 16 } in
  let result = S.run (fake_game_steps game) in
  (result, Buffer.contents game.pressed, game.state)

let saved = function Ok () -> true | Error _ -> false

let test_frames_read _ =
  let s = screen "slope-staff-congrats-dialog" in
  assert_that s.dialog (equal_to Sv_readers.Dialog_box.Finished);
  assert_that s.menu_open (equal_to false);
  assert_that (screen "slope-top-overworld").dialog
    (equal_to Sv_readers.Dialog_box.No_dialog);
  assert_that (screen "slope-top-overworld").overworld (equal_to true);
  assert_that (screen "grusha-main-menu").menu_open (equal_to true);
  assert_that (screen "grusha-main-menu").overworld (equal_to false)

(* The flash after_run stopped on: the overworld's ball, no dialog box. *)
let test_flash_reads_overworld _ =
  let probes = List.assoc "slope-flash-overworld" frames in
  let m : Effects.measurements = { seq = 5069; t_ms = 0.; probes } in
  assert_that (Sv_readers.Overworld.shown m) (equal_to true);
  assert_that
    (Sv_readers.Dialog_box.read m)
    (equal_to Sv_readers.Dialog_box.No_dialog)

let test_overworld_save _ =
  let result, pressed, _ = save_from Overworld in
  assert_that (saved result) (equal_to true);
  (* X, R, A, B, then the B mash back to the overworld. *)
  assert_that (String.sub pressed 0 4) (equal_to ~printer:Fun.id "XRAB")

let test_talk_up_takes_b _ =
  let result, pressed, state = save_from Talk in
  assert_that (saved result) (equal_to true);
  assert_that (String.sub pressed 0 5) (equal_to ~printer:Fun.id "BXRAB");
  assert_that (state = Overworld) (equal_to true)

(* The end save's way out of the menu (run_to_overworld), on a game whose menu
   takes [closes_after] presses of B to close once the save is made ([None]:
   it never closes) and shows [closed] after that. Each B pressed from then on
   is counted where it landed: on the menu, or after it closed, where on foot
   it would toggle the crouch. *)
type exit_game = {
  mutable at : state;
  mutable time : float;
  mutable menu_b : int;
  mutable stray_b : int;
}

let exit_press g ~closes_after (b : Wire.button) =
  match (g.at, b) with
  | Saved_menu, B when Some g.menu_b = closes_after ->
      g.stray_b <- g.stray_b + 1
  | Saved_menu, B -> g.menu_b <- g.menu_b + 1
  | _ -> g.at <- next g.at b

let exit_send g ~closes_after (c : Wire.command) =
  match c with
  | Wait { wait_ms } -> g.time <- g.time +. float_of_int wait_ms
  | Press { buttons; hold_ms; cooldown_ms; _ } ->
      g.time <- g.time +. float_of_int (hold_ms + cooldown_ms);
      List.iter (exit_press g ~closes_after) buttons

let bedroom : S.screen =
  {
    menu_open = false;
    overworld = false;
    yes_no = Not_shown;
    dialog = No_dialog;
  }

let end_save ?(closed = screen (frame_of Overworld)) ~closes_after () =
  let g = { at = Overworld; time = 0.; menu_b = 0; stray_b = 0 } in
  let steps : S.game_steps =
    {
      read_screen =
        (fun () ->
          if g.at = Saved_menu && Some g.menu_b = closes_after then closed
          else screen (frame_of g.at));
      submit = List.iter (exit_send g ~closes_after);
      now = (fun () -> g.time);
      log = ignore;
    }
  in
  let result = S.run_to_overworld steps in
  (result, g.menu_b, g.stray_b)

(* B only while the menu shows: as many as it takes to close, none after. *)
let test_end_save_no_stray_b presses _ =
  let result, menu_b, stray_b = end_save ~closes_after:(Some presses) () in
  assert_that result (is_ok_and_holds (equal_to ()));
  assert_that menu_b (equal_to presses);
  assert_that stray_b (equal_to 0)

let test_end_save_menu_stays _ =
  let result, menu_b, _ = end_save ~closes_after:None () in
  assert_that
    (Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code) result)
    (is_error_and_holds (equal_to "save_failed"));
  assert_that menu_b (equal_to 10)

(* The bedroom the game starts in has no minimap: the menu gone is the end. *)
let test_end_save_no_minimap _ =
  let result, menu_b, stray_b =
    end_save ~closed:bedroom ~closes_after:(Some 1) ()
  in
  assert_that result (is_ok_and_holds (equal_to ()));
  assert_that menu_b (equal_to 1);
  assert_that stray_b (equal_to 0)

let () =
  run_test_tt_main
    ("tutorial_save"
    >::: [
           "the fixture frames read as the save expects" >:: test_frames_read;
           "after_run's flash reads as the overworld"
           >:: test_flash_reads_overworld;
           "from the overworld: X, R, A, B" >:: test_overworld_save;
           "a talk up: B closes it, then X" >:: test_talk_up_takes_b;
           "end save, menu closed by one B: one B"
           >:: test_end_save_no_stray_b 1;
           "end save, menu closed by the third B: three B"
           >:: test_end_save_no_stray_b 3;
           "end save, the menu never closes: save_failed after 10 B"
           >:: test_end_save_menu_stays;
           "end save with no minimap: one B, then the menu gone"
           >:: test_end_save_no_minimap;
         ])
