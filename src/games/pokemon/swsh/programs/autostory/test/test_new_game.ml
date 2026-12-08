(* Unit tests for Swsh_autostory.New_game and Swsh_actions.New_game_choices.
   [fake_game_steps] stands in for the Switch HOME screen, SwSh's language
   grid, the 2x4 look picker, the Switch OS QWERTY keyboard, the final Yes/No
   confirm screen, and the daemon's wall-clock timer: each controller command
   advances the fake clock and mutates the simulated screen state. *)

open OUnit2
open Matchers
module NG = Swsh_autostory.New_game
module Choices = Swsh_actions.New_game_choices
module Story = Swsh_autostory.Story_checkpoint
module KB = Switch.Code_keyboard

(* Re-declared so [ppx_test_matcher] derives [match_cause] and [ppx_deriving]
   derives [show_choices]. *)
type cause = Engine_run.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher]

type choices = Choices.t = { language : string; look : int; name : string }
[@@deriving show]

type phase =
  | Home
  | Language of int
  | Look of int option
  | Keyboard of { cursor : KB.key; shifted : bool; typed : char list }
  | Confirm
  | Cutscene

let empty_screen : NG.screen =
  {
    home = false;
    language_slot = None;
    look_slot = None;
    keyboard_cursor = None;
    text_pixels = 0;
    confirm_yes = false;
  }

let keyboard_rows =
  [| "1234567890-"; "QWERTYUIOP/"; "ASDFGHJKL:'"; "ZXCVBNM,.?!" |]

let char_at ~shifted (k : KB.key) =
  let ch = keyboard_rows.(k.row).[k.col] in
  if shifted then ch else Char.lowercase_ascii ch

let move_language cur = function
  | Wire.Right -> min 9 (cur + 5)
  | Wire.Left -> max 0 (cur - 5)
  | Wire.Down -> if cur mod 5 < 4 then cur + 1 else cur
  | Wire.Up -> if cur mod 5 > 0 then cur - 1 else cur
  | _ -> cur

let move_look cur (stick : Wire.stick) =
  let x, y = (stick :> float * float) in
  match cur with
  | None -> Some 1
  | Some n ->
      let col = (n - 1) mod 4 and row = (n - 1) / 4 in
      let col =
        if x > 0.5 then min 3 (col + 1)
        else if x < -0.5 then max 0 (col - 1)
        else col
      in
      let row =
        if y < -0.5 then min 1 (row + 1)
        else if y > 0.5 then max 0 (row - 1)
        else row
      in
      Some ((row * 4) + col + 1)

let move_cursor (k : KB.key) = function
  | Wire.Right -> { k with col = (k.col + 1) mod 12 }
  | Wire.Left -> { k with col = (k.col + 11) mod 12 }
  | Wire.Down -> { k with row = min 3 (k.row + 1) }
  | Wire.Up -> { k with row = max 0 (k.row - 1) }
  | _ -> k

type sim = {
  mutable phase : phase;
  mutable now_ms : float;
  mutable launched : bool;
  mutable chosen_lang : int option;
  mutable chosen_look : int option;
  mutable chosen_name : string option;
  mutable confirmed : bool;
}

let make_sim initial =
  {
    phase = initial;
    now_ms = 0.;
    launched = false;
    chosen_lang = None;
    chosen_look = None;
    chosen_name = None;
    confirmed = false;
  }

let screen_of_sim sim =
  match sim.phase with
  | Home -> { empty_screen with home = true }
  | Language slot -> { empty_screen with language_slot = Some slot }
  | Look slot -> { empty_screen with look_slot = slot }
  | Keyboard { cursor; typed; _ } ->
      {
        empty_screen with
        keyboard_cursor = Some cursor;
        text_pixels = List.length typed * 110;
      }
  | Confirm -> { empty_screen with confirm_yes = true }
  | Cutscene -> empty_screen

let apply_cmd ?(confirm_opens = true) ?(confirm_dismisses = true) sim = function
  | Wire.Wait { wait_ms } -> sim.now_ms <- sim.now_ms +. float_of_int wait_ms
  | Wire.Press { buttons; left_stick; hold_ms; cooldown_ms; _ } -> (
      sim.now_ms <- sim.now_ms +. float_of_int (hold_ms + cooldown_ms);
      match (sim.phase, buttons, left_stick) with
      | Language slot, [ Wire.A ], _ ->
          sim.chosen_lang <- Some slot;
          sim.phase <- Look (Some 1)
      | Language slot, [ btn ], _ ->
          sim.phase <- Language (move_language slot btn)
      | Look (Some n), [ Wire.A ], _ ->
          sim.chosen_look <- Some n;
          sim.phase <-
            Keyboard
              { cursor = { row = 1; col = 0 }; shifted = false; typed = [] }
      | Look cur, [], Some stick -> sim.phase <- Look (move_look cur stick)
      | Keyboard kb, [ Wire.LStick ], _ ->
          sim.phase <- Keyboard { kb with shifted = not kb.shifted }
      | Keyboard kb, [ Wire.A ], _ ->
          let ch = char_at ~shifted:kb.shifted kb.cursor in
          sim.phase <-
            Keyboard { kb with shifted = false; typed = ch :: kb.typed }
      | Keyboard kb, [ Wire.Plus ], _ ->
          let name =
            String.init (List.length kb.typed) (fun i ->
                List.nth (List.rev kb.typed) i)
          in
          sim.chosen_name <- Some name;
          if confirm_opens then sim.phase <- Confirm
      | Keyboard kb, [ btn ], _ ->
          sim.phase <- Keyboard { kb with cursor = move_cursor kb.cursor btn }
      | Confirm, [ Wire.A ], _ ->
          if confirm_dismisses then (
            sim.confirmed <- true;
            sim.phase <- Cutscene)
      | _ -> ())

let fake_game_steps ?(launch_result = Ok ()) ?(after_launch = Language 0)
    ?(confirm_opens = true) ?(confirm_dismisses = true) sim : NG.game_steps =
  {
    read_screen = (fun () -> screen_of_sim sim);
    submit =
      (fun cmds ->
        List.iter (apply_cmd ~confirm_opens ~confirm_dismisses sim) cmds);
    launch =
      (fun () ->
        sim.launched <- true;
        (match launch_result with
        | Ok () -> sim.phase <- after_launch
        | Error _ -> ());
        launch_result);
    now = (fun () -> sim.now_ms);
    log = ignore;
  }

let test_happy_path_default _ =
  let sim = make_sim Home in
  let steps = fake_game_steps sim in
  assert_that (NG.run steps Choices.default) is_ok;
  assert_bool "launched from HOME" sim.launched;
  assert_that sim.chosen_lang (is_some_and (equal_to ~printer:string_of_int 0));
  assert_that sim.chosen_look (is_some_and (equal_to ~printer:string_of_int 1));
  assert_that sim.chosen_name (is_some_and (equal_to ~printer:Fun.id "Shield"));
  assert_bool "confirmed Yes" sim.confirmed

let test_happy_path_custom_choices _ =
  let sim = make_sim Home in
  let steps = fake_game_steps sim in
  let choices : Choices.t = { language = "ja"; look = 6; name = "Hi" } in
  assert_that (NG.run steps choices) is_ok;
  assert_that sim.chosen_lang (is_some_and (equal_to ~printer:string_of_int 6));
  assert_that sim.chosen_look (is_some_and (equal_to ~printer:string_of_int 6));
  assert_that sim.chosen_name (is_some_and (equal_to ~printer:Fun.id "Hi"));
  assert_bool "confirmed Yes" sim.confirmed

let test_plan_runs_through_overworld _ =
  let plan =
    match Swsh_engine.Plan_decode.load "../plans/00.00-new-game.plan.json" with
    | Ok p -> p
    | Error msg -> assert_failure msg
  in
  let sim = make_sim Home in
  let ng_steps = fake_game_steps sim in
  let events_done = ref [] in
  let run_new_game _ args =
    match Choices.of_args args with
    | Error msg -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" msg)
    | Ok choices ->
        let r = NG.run ng_steps choices in
        events_done := "new_game" :: !events_done;
        r
  in
  let unsupported a =
    Error (Engine_run.Failure.cause ~repeats:true "unsupported" a)
  in
  let walk : Swsh_actions.Screen_walk.game_steps =
    {
      submit = ignore;
      race = (fun _ ~stop:_ ~until_screen:_ -> Finished);
      confirm_control = (fun () -> Ok ());
      read_screen = (fun () -> { at_ms = 0.; observation = Overworld });
      watch_area_banner = (fun walk -> walk ());
      log = ignore;
    }
  in
  let story_steps : Story.game_steps =
    {
      walk;
      mash_until_overworld =
        (fun ~flee:_ ~b_after_a:_ ~timeout_ms:_ ->
          events_done := "overworld" :: !events_done;
          Ok ());
      open_menu = (fun () -> unsupported "open_menu");
      align_camera = (fun _ -> unsupported "align_camera");
      herd_wooloo = (fun _ -> unsupported "herd_wooloo");
      game_actions = [ ("new_game", run_new_game) ];
      load_map = (fun _ -> Error "no maps");
      read_position = (fun () -> None);
      run_builtin = (fun _ -> unsupported "builtin");
      save = (fun () -> Ok ());
      log = ignore;
    }
  in
  assert_that (Story.run story_steps plan) is_ok;
  assert_that (List.rev !events_done)
    (equal_to ~printer:[%show: string list] [ "new_game"; "overworld" ]);
  assert_that sim.chosen_name (is_some_and (equal_to ~printer:Fun.id "Shield"))

let fails_with code ~repeats =
  is_error_and_holds
    (match_cause
       ~code:(equal_to ~printer:Fun.id code)
       ~detail:__
       ~repeats:(equal_to ~printer:string_of_bool repeats))

let test_not_on_home_refused _ =
  let sim = make_sim Cutscene in
  let steps = fake_game_steps sim in
  assert_that
    (NG.run steps Choices.default)
    (fails_with "new_game_refused" ~repeats:true);
  assert_bool "did not launch" (not sim.launched)

let test_launch_failed _ =
  let sim = make_sim Home in
  let steps = fake_game_steps ~launch_result:(Error "tile missing") sim in
  assert_that
    (NG.run steps Choices.default)
    (fails_with "new_game_failed" ~repeats:false)

let test_language_timeout _ =
  let sim = make_sim Home in
  let steps = fake_game_steps ~after_launch:Cutscene sim in
  assert_that
    (NG.run steps Choices.default)
    (fails_with "new_game_failed" ~repeats:false)

let test_submit_confirm_timeout _ =
  let sim = make_sim Home in
  let steps = fake_game_steps ~confirm_opens:false sim in
  assert_that
    (NG.run steps { language = "en"; look = 1; name = "A" })
    (fails_with "new_game_failed" ~repeats:false)

let test_confirm_stays_timeout _ =
  let sim = make_sim Home in
  let steps = fake_game_steps ~confirm_dismisses:false sim in
  assert_that
    (NG.run steps { language = "en"; look = 1; name = "A" })
    (fails_with "new_game_failed" ~repeats:false)

let test_invalid_choices_fail_before_launch _ =
  let sim = make_sim Home in
  let steps = fake_game_steps sim in
  assert_that
    (NG.run steps { language = "xx"; look = 1; name = "A" })
    (fails_with "bad_args" ~repeats:true);
  assert_bool "did not launch" (not sim.launched)

let test_options_override_plan_args _ =
  let from_plan =
    match
      Choices.of_args
        [
          ("language", `String "en");
          ("look", `Int 1);
          ("name", `String "Shield");
        ]
    with
    | Ok c -> c
    | Error msg -> assert_failure msg
  in
  let opts =
    match
      Run_options.check Choices.decls
        [ ("language", "fr"); ("look", "4"); ("name", "Sonia") ]
    with
    | Ok o -> o
    | Error msg -> assert_failure msg
  in
  assert_that
    (Choices.over_options opts from_plan)
    (is_ok_and_holds
       (equal_to ~printer:show_choices
          { language = "fr"; look = 4; name = "Sonia" }))

let test_choices_validation _ =
  assert_that (Choices.problem Choices.default) is_none;
  assert_that
    (Choices.problem { Choices.default with language = "pt" })
    (is_some_and __);
  assert_that
    (Choices.problem { Choices.default with look = 0 })
    (is_some_and __);
  assert_that
    (Choices.problem { Choices.default with look = 9 })
    (is_some_and __);
  assert_that
    (Choices.problem { Choices.default with name = "" })
    (is_some_and __);
  assert_that
    (Choices.problem { Choices.default with name = "ThirteenChars" })
    (is_some_and __);
  assert_that
    (Choices.problem { Choices.default with name = "A@B" })
    (is_some_and __);
  assert_that (Choices.of_args [ ("starter", `String "scorbunny") ]) is_error

let () =
  run_test_tt_main
    ("swsh_new_game"
    >::: [
           "happy path default" >:: test_happy_path_default;
           "happy path custom choices" >:: test_happy_path_custom_choices;
           "plan runs through overworld" >:: test_plan_runs_through_overworld;
           "not on home refused" >:: test_not_on_home_refused;
           "launch failed" >:: test_launch_failed;
           "language timeout" >:: test_language_timeout;
           "submit confirm timeout" >:: test_submit_confirm_timeout;
           "confirm stays timeout" >:: test_confirm_stays_timeout;
           "invalid choices fail before launch"
           >:: test_invalid_choices_fail_before_launch;
           "options override plan args" >:: test_options_override_plan_args;
           "choices validation" >:: test_choices_validation;
         ])
