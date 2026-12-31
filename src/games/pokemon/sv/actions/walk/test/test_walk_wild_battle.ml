(* Sv_walk.Walk_wild_battle: a wild battle that interrupts a walk is fought
   (Fight, then the selected move), B on dialog, and fled after 3 turns not won;
   after a win, an evolution runs with A (never B), a move's Yes/No is
   declined and an evolution's move is not learned (B on its "Forget a move" /
   "Keep current moves" choice, or on a list to forget from that an A
   opened), by the
   shared Level_up's decisions on SV's level-up steps; when
   the lead faints, Run is chosen on the next-Pokémon prompt, then the lead is
   Auto Healed on a walk that fights, and left on a walk that runs.

   Fakes: [fake_game_steps] plays a scripted list of screens, one per command
   batch submitted (the last one stays), recording each button pressed ("wait"
   for a wait) and advancing a fake clock by each command's time. A frame
   [until_a] stays until a batch presses A. *)

open OUnit2
open Matchers
module WB = Sv_walk.Walk_wild_battle

type frame = {
  overworld : bool;
  dialog : bool;
  battle : int option;
  move : int option;
  prompt : int option;  (** the faint prompt's lit row *)
  scene : Sv_readers.Evolution_scene.t;
  yes_no : bool;
  choice : Sv_readers.Move_learn_choice.t;
  forget_cursor : int option;  (** the list to forget from's cursor row *)
  until_a : bool;  (** stays until A is pressed, as a line the game waits on *)
  until_b : bool;  (** stays until B is pressed, as a submenu B closes *)
  until_down : bool;
      (** stays until Down moves the cursor or B backs out, as a refused move *)
  teal : bool;  (** the dialog reads as the teal box, not a person's grey one *)
  grey : bool;  (** the screen read's grey box: the blackout's line *)
  menu_open : bool;  (** the main menu *)
  lead_card : Sv_walk.Lead_auto_heal.lead_card;
      (** the main menu's lead card read *)
}

let blank =
  {
    overworld = false;
    dialog = false;
    battle = None;
    move = None;
    prompt = None;
    scene = Not_shown;
    yes_no = false;
    choice = Not_shown;
    forget_cursor = None;
    until_a = false;
    until_b = false;
    until_down = false;
    teal = false;
    grey = false;
    menu_open = false;
    lead_card = Unread;
  }

let menu slot = { blank with battle = Some slot }
let moves = { blank with move = Some 0 }
let dialog = { blank with dialog = true }
let overworld = { blank with overworld = true }

(* The overworld back for good: on every look of the fight's 1 s hold. *)
let back = List.init 5 (fun _ -> overworld)

let fake_game_steps ?(clock = ref 0.) ?(fled = ref None) frames =
  let frames = ref frames in
  let pressed = ref [] in
  let lines = ref [] in
  let current () = List.hd !frames in
  let advance ~a ~b ~down =
    match !frames with
    | f :: (_ :: _ as rest)
      when (a || not f.until_a) && (b || not f.until_b)
           && (down || b || not f.until_down) ->
        frames := rest
    | _ -> ()
  in
  let run = function
    | Wire.Wait { wait_ms } ->
        pressed := "wait" :: !pressed;
        clock := !clock +. float_of_int wait_ms
    | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
        List.iter
          (fun b -> pressed := Wire.string_of_button b :: !pressed)
          buttons;
        clock := !clock +. float_of_int (hold_ms + cooldown_ms)
  in
  let pressed_button button = function
    | Wire.Press { buttons; _ } -> List.mem button buttons
    | Wire.Wait _ -> false
  in
  let submit cs =
    List.iter run cs;
    advance
      ~a:(List.exists (pressed_button Wire.A) cs)
      ~b:(List.exists (pressed_button Wire.B) cs)
      ~down:(List.exists (pressed_button Wire.Down) cs)
  in
  let log l = lines := l :: !lines in
  let level_screen () : Sv_actions.Battle_level_up_steps.screen =
    let f = current () in
    {
      scene = f.scene;
      dialog = (if f.dialog then Finished else No_dialog);
      yes_no = f.yes_no;
      choice = f.choice;
      forget_cursor = f.forget_cursor;
    }
  in
  let steps : WB.game_steps =
    {
      read_screen =
        (fun () ->
          let f = current () in
          { dialog = f.dialog; overworld = f.overworld; grey_box = f.grey });
      read_grey_box =
        (fun () ->
          let f = current () in
          f.dialog && not f.teal);
      read_battle_slot = (fun () -> (current ()).battle);
      read_move_slot = (fun () -> (current ()).move);
      read_next_pokemon_prompt = (fun () -> (current ()).prompt);
      level_up =
        Sv_actions.Battle_level_up_steps.make ~read_screen:level_screen ~submit
          ~now:(fun () -> !clock)
          ~log;
      auto_heal =
        {
          menu =
            {
              read_screen =
                (fun () ->
                  let f = current () in
                  {
                    overworld = f.overworld;
                    menu_open = f.menu_open;
                    map = Not_shown;
                    map_region = None;
                    place_menu = No_menu;
                    dialog = (if f.dialog then Finished else No_dialog);
                  });
              read_pokecenter_icons = (fun () -> Some []);
              read_fast_travel_icons = (fun () -> Some []);
              read_map_window = (fun () -> None);
              submit;
              now = (fun () -> !clock);
              failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
              log;
            };
          move_to_lead_card =
            (fun () ->
              pressed := "lead card" :: !pressed;
              Ok ());
          read_lead_card = (fun () -> (current ()).lead_card);
        };
      last_flee = (fun () -> !fled);
      record_flee = (fun ms -> fled := Some ms);
      submit;
      now = (fun () -> !clock);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
      log;
    }
  in
  (steps, (fun () -> List.rev !pressed), fun () -> List.rev !lines)

let check ?(ride = false) ?wild_move frames =
  let steps, pressed, lines = fake_game_steps frames in
  let res =
    WB.check_interrupt steps ~wild:(Fight wild_move) ~ride ~expect_talk:false ()
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, pressed (), lines ())

let battle_over =
  is_ok_and_holds (equal_to Sv_actions.Walk_interrupt.Battle_over)

let buttons = equal_to ~printer:(String.concat " ")
let first n l = List.filteri (fun i _ -> i < n) l
let after n l = List.filteri (fun i _ -> i >= n) l
let no_waits = List.filter (fun b -> b <> "wait")
let logged line lines = assert_that (List.mem line lines) (equal_to true)

(* One wild battle met under the walk's [wild] policy, on the clock given and
   with the checkpoint run's last flee in [fled] (a later battle of the same
   run shares both). *)
let meet ?clock ?fled wild frames =
  let steps, pressed, lines = fake_game_steps ?clock ?fled frames in
  let res =
    WB.check_interrupt steps ~wild ~ride:true ~expect_talk:false ()
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, no_waits (pressed ()), lines ())

let test_wins_in_one_turn _ =
  let res, pressed, lines =
    check [ menu 1; menu 0; moves; blank; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that (first 5 pressed) (buttons [ "Up"; "A"; "A"; "wait"; "B" ]);
  logged "won wild battle in 1 turn(s); back in the overworld." lines

(* A fire move's flames cross the radar's ball box for about 0.5 s and read
   as the overworld for a frame or two. The foe survives the hit, so the
   battle goes on: the fight waits for the overworld to hold, fights a second
   turn, and wins then. *)
let test_move_flash_is_not_the_overworld _ =
  let res, pressed, lines =
    check
      [
        menu 0;
        moves;
        blank;
        overworld;
        blank;
        dialog;
        dialog;
        menu 0;
        moves;
        blank;
        dialog;
        overworld;
      ]
  in
  assert_that res battle_over;
  assert_that (first 4 (no_waits pressed)) (buttons [ "A"; "A"; "B"; "B" ]);
  logged "won wild battle in 2 turn(s); back in the overworld." lines

(* A dialog over the overworld after the win: A on it (B could cancel an
   evolution's first line), a wait on the blank frame between. *)
let test_dialog_after_win_gets_a _ =
  let over_overworld = { overworld with dialog = true } in
  let res, pressed, _ =
    check
      ([ menu 0; moves; dialog ]
      @ back
      @ [ over_overworld; blank; over_overworld; overworld ])
  in
  assert_that res battle_over;
  assert_that
    (List.filter (fun b -> b <> "wait") pressed)
    (buttons [ "A"; "A"; "B"; "A"; "A" ])

(* A crowded cave: the next wild battle starts as the win's dialog clears.
   The clearing stops at its menu (A there would choose Fight and play the
   battle blind) and hands the battle to the walk. *)
let test_new_battle_after_win_ends_the_clearing _ =
  let over_overworld = { overworld with dialog = true } in
  let res, pressed, lines =
    check ([ menu 0; moves; dialog ] @ back @ [ over_overworld; menu 0 ])
  in
  assert_that res battle_over;
  logged "a new wild battle's menu after the win: the walk fights it." lines;
  assert_that
    (List.filter (fun b -> b <> "wait") pressed)
    (buttons [ "A"; "A"; "B"; "A" ])

let before = { blank with scene = Before }
let lit = { blank with scene = Lit }

(* The evolution's scene after the win: A on "What? ... is evolving!" and
   through the scene, never B, and Level_up logs it let run. *)
let test_evolution_after_win_runs _ =
  let res, pressed, lines =
    check
      [
        menu 0;
        moves;
        dialog;
        overworld;
        { before with dialog = true };
        before;
        before;
        { lit with dialog = true };
        overworld;
      ]
  in
  assert_that res battle_over;
  assert_that
    (List.filter (fun b -> b <> "wait") pressed)
    (buttons [ "A"; "A"; "B"; "A"; "A"; "A"; "A" ]);
  logged "Level up: slot 1: evolving, let it run." lines

(* A move to learn after the win (Skip Move Learning off): No (B), and
   nothing else pressed on it. *)
let test_learn_prompt_after_win_declined _ =
  let prompt = { overworld with dialog = true; yes_no = true } in
  let res, pressed, lines =
    check ([ menu 0; moves; dialog ] @ back @ [ prompt; overworld ])
  in
  assert_that res battle_over;
  assert_that
    (List.filter (fun b -> b <> "wait") pressed)
    (buttons [ "A"; "A"; "B"; "B" ]);
  logged "Level up: slot 1: declined an unread move." lines

(* 09.06 testing-6: Kirlia evolved into Gardevoir in the field after the win
   and was offered Dazzling Gleam with four moves known. The choice read: B,
   then A on "did not learn". *)
let line = { overworld with dialog = true; until_a = true }

let test_evolution_move_kept_out _ =
  let choice c = { overworld with dialog = true; choice = c } in
  let res, pressed, lines =
    check
      [
        menu 0;
        moves;
        dialog;
        overworld;
        line;
        { (choice On_forget) with until_b = true };
        line;
        overworld;
      ]
  in
  assert_that res battle_over;
  assert_that (no_waits pressed) (buttons [ "A"; "A"; "B"; "A"; "B"; "A" ]);
  logged "Level up: slot 1: declined an unread move." lines

(* 09.06 testing-6 again: the A on the message before took "Forget a move" as
   the choice showed, and the list to forget from came up. B backs out of it
   (inferred: no run frame shows it), and A on the question after: the four
   moves stay. *)
let test_forget_list_left_with_b _ =
  let res, pressed, lines =
    check
      [
        menu 0;
        moves;
        dialog;
        overworld;
        line;
        { blank with forget_cursor = Some 0; until_b = true };
        { line with yes_no = true; forget_cursor = Some 0 };
        line;
        overworld;
      ]
  in
  assert_that res battle_over;
  assert_that (no_waits pressed) (buttons [ "A"; "A"; "B"; "A"; "B"; "A"; "A" ]);
  logged "Level up: slot 1: declined an unread move." lines

(* 05.01 testing-4: a walk that ends in a talk meets a wild battle; 5.6 s
   after the overworld is back, the lead's evolution starts in the field with
   "Oh!?" (a dialog over the overworld the game waits on), plays 9 s with no
   dialog after A, then says it evolved and learned a move. The clearing
   after the win goes through all of it with A (never B, which would cancel
   it), so the walk's next look sees the overworld, not a talk. *)
let late_evolution =
  let field n = List.init n (fun _ -> overworld) in
  [ menu 0; moves; dialog ]
  @ back @ field 14 @ [ line ] @ field 22 @ [ line; line ] @ [ overworld ]

let test_late_evolution_is_not_the_talk _ =
  let steps, pressed, _ = fake_game_steps late_evolution in
  let look () =
    WB.check_interrupt steps ~wild:(Fight None) ~ride:false ~expect_talk:true ()
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that (look ()) battle_over;
  (* The resumed leg reads where it is and turns the camera: about 3 s. *)
  List.iter steps.submit
    (List.init 8 (fun _ -> [ Wire.Wait { wait_ms = 400 } ]));
  assert_that (look ())
    (is_ok_and_holds (equal_to Sv_actions.Walk_interrupt.Continue));
  assert_that (no_waits (pressed ())) (buttons [ "A"; "A"; "B"; "A"; "A"; "A" ])

(* The overworld back after the win, with no dialog: the walk resumes about
   3 s later, 1 s that it holds and 2 s of watch. *)
let test_no_dialog_resumes_after_3_s _ =
  let steps, pressed, _ =
    fake_game_steps [ menu 0; moves; dialog; overworld ]
  in
  let back_at = ref None in
  let read_screen () =
    let s = steps.read_screen () in
    if s.overworld && Option.is_none !back_at then
      back_at := Some (steps.now ());
    s
  in
  let res =
    WB.check_interrupt { steps with read_screen } ~wild:(Fight None) ~ride:true
      ~expect_talk:false ()
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res battle_over;
  let waited = steps.now () -. Option.value !back_at ~default:0. in
  assert_that waited (ge (module Float_ord) 3000.);
  assert_that waited (le (module Float_ord) 3500.);
  assert_that (no_waits (pressed ())) (buttons [ "A"; "A"; "B" ])

(* The resumed walk's legs: about 3 s of reads, turns and holds. *)
let walk_on steps =
  List.iter steps.WB.submit
    (List.init 8 (fun _ -> [ Wire.Wait { wait_ms = 400 } ]))

let look_on_ride steps =
  WB.check_interrupt steps ~wild:(Fight None) ~ride:true ~expect_talk:false ()
  |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)

(* 05.11's rides: an evolution's "Oh!?" 3.6-5.6 s after the win, over the
   overworld, shows after the walk has resumed: its next look goes through
   it with A, never B. *)
let test_late_dialog_on_the_resumed_walk_gets_a _ =
  let steps, pressed, lines = fake_game_steps late_evolution in
  assert_that (look_on_ride steps) battle_over;
  walk_on steps;
  assert_that (look_on_ride steps)
    (is_ok_and_holds (equal_to Sv_actions.Walk_interrupt.Continue));
  walk_on steps;
  assert_that (look_on_ride steps) battle_over;
  assert_that (no_waits (pressed ())) (buttons [ "A"; "A"; "B"; "A"; "A"; "A" ]);
  logged
    "a dialog over the overworld (a late evolution?); going through it with A."
    (lines ())

(* The late evolution's scene, off the overworld, is what the resumed walk's
   look sees ("What? ... is evolving!" waits on A): no battle menu and a
   dialog by the ride's deadline, which a call's B would have cancelled.
   Level_up answers it with A and lets it run. *)
let test_late_evolution_scene_on_the_walk_runs _ =
  let evolving = { before with dialog = true; until_a = true } in
  let steps, pressed, lines =
    fake_game_steps
      ([ menu 0; moves; dialog ]
      @ back
      @ List.init 7 (fun _ -> overworld)
      @ [ evolving; before; { lit with dialog = true }; overworld ])
  in
  assert_that (look_on_ride steps) battle_over;
  walk_on steps;
  assert_that (look_on_ride steps) battle_over;
  assert_that (no_waits (after 3 (pressed ()))) (buttons [ "A"; "A"; "A" ]);
  logged "Level up: slot 1: evolving, let it run." (lines ())

(* A wild battle's intro on a walk that waits for a talk (05.20's walk to
   Clive): 8 s of transition frames (no overworld, no dialog, no menu), then the
   battle menu. The walk waits out the intro for the menu and fights, rather
   than taking the transition for the talk. *)
let intro_then_battle =
  List.init 20 (fun _ -> blank) @ [ menu 0; moves; dialog; overworld ]

let look_for_talk frames =
  let steps, pressed, _ = fake_game_steps frames in
  let res =
    WB.check_interrupt steps ~wild:(Fight None) ~ride:false ~expect_talk:true ()
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, pressed ())

let test_battle_intro_is_not_the_talk _ =
  let res, pressed = look_for_talk intro_then_battle in
  assert_that res battle_over;
  assert_that (no_waits pressed) (buttons [ "A"; "A"; "B" ])

(* 05.20 testing-15's walk along the fence: a wild Glimmet's battle opens
   with 3 s of transition frames, then 0.5 s of a fade to black that the
   dialog reader takes for the teal box printing (the band (8, 32, 32), no
   arrow), with no overworld, then the battle menu. Off the overworld only a
   person's grey box is the talk: the walk fights the battle, where it took
   the fade for the talk and the next event fought the Glimmet as the gate
   grunt. *)
let fade = { dialog with teal = true }

let dark_opening =
  List.init 8 (fun _ -> blank)
  @ List.init 4 (fun _ -> fade)
  @ [ menu 0; moves; dialog; overworld ]

let test_fade_to_battle_is_not_the_talk _ =
  let res, pressed = look_for_talk dark_opening in
  assert_that res battle_over;
  assert_that (no_waits pressed) (buttons [ "A"; "A"; "B" ])

(* 99.80 testing-2's walk along the fence (a Foongus): the hold ends in the
   battle's opening, then about 3 s of the fade reading as the teal box
   printing before the battle shows and its menu comes. The walk fights it;
   a build without #1198 took the fade for the talk, skipped the route and
   left the next walk and ensure_overworld in the intro. *)
let long_fade =
  [ blank ] @ List.init 8 (fun _ -> fade) @ List.init 4 (fun _ -> blank)

let test_long_fade_is_not_the_talk _ =
  let res, pressed =
    look_for_talk (long_fade @ [ menu 0; moves; dialog; overworld ])
  in
  assert_that res battle_over;
  assert_that (no_waits pressed) (buttons [ "A"; "A"; "B" ])

(* A teal box off the overworld that no battle follows still ends the wait
   for a talk, at the 12 s deadline, with nothing pressed. *)
let test_teal_box_is_the_talk_at_the_deadline _ =
  let res, pressed = look_for_talk [ fade ] in
  assert_that res
    (is_ok_and_holds (equal_to Sv_actions.Walk_interrupt.Talk_started));
  assert_that (no_waits pressed) (equal_to [])

(* The talk itself, a person's grey box, reads as a dialog at once. *)
let test_talk_dialog_is_the_talk _ =
  let res, pressed = look_for_talk [ dialog ] in
  assert_that res
    (is_ok_and_holds (equal_to Sv_actions.Walk_interrupt.Talk_started));
  assert_that pressed (equal_to [])

(* Dark tall grass by the Poison base's fence (05.20 testing-7's wire log:
   the band (12, 49, 36), stddevs summing to 5 to 11) reads as the dialog band
   over the overworld for a frame or two, then not as the player moves on: the
   walk goes on. *)
let grass_band = { overworld with dialog = true }

let test_grass_band_is_not_the_talk _ =
  let res, _ = look_for_talk [ grass_band; overworld ] in
  assert_that res
    (is_ok_and_holds (equal_to Sv_actions.Walk_interrupt.Continue));
  let res, _ = look_for_talk [ grass_band; grass_band; overworld ] in
  assert_that res
    (is_ok_and_holds (equal_to Sv_actions.Walk_interrupt.Continue))

(* A talk over the overworld holds on both confirming reads, the stick forward
   300 ms before each. *)
let test_talk_over_overworld_holds _ =
  let res, pressed = look_for_talk [ grass_band ] in
  assert_that res
    (is_ok_and_holds (equal_to Sv_actions.Walk_interrupt.Talk_started));
  (* The stick is no button: nothing pressed, nothing answered. *)
  assert_that (no_waits pressed) (equal_to [])

let attack_turn = [ menu 0; moves; dialog ]

(* Fight, the first move, B on the dialog after it: one turn's presses. *)
let turn_presses = [ "A"; "A"; "B" ]
let turns n = List.concat (List.init n (fun _ -> turn_presses))
let three_turns = List.length (turns 3)

let test_flees_after_three_turns _ =
  let res, pressed, lines =
    check
      (attack_turn @ attack_turn @ attack_turn @ [ menu 0; menu 3; overworld ])
  in
  assert_that res battle_over;
  assert_that (first three_turns pressed) (buttons (turns 3));
  assert_that (after three_turns pressed) (buttons [ "Up"; "A" ]);
  logged "wild battle not won in 3 turns; fleeing." lines

(* Up from Fight wraps to Run, then A: a flee's presses. *)
let run_frames = [ menu 0; menu 3; overworld ]
let run_presses = [ "Up"; "A" ]
let ms_after_flee clock ms = clock := !clock +. ms

(* "wild": "flee": Run at once, no move tried, and the walk goes on. *)
let test_flee_policy_runs_at_once _ =
  let res, pressed, lines = meet Flee run_frames in
  assert_that res battle_over;
  assert_that pressed (buttons run_presses);
  logged "wild battle interrupted the walk; fleeing." lines

(* After Run the looks are 100 ms apart: the player stands as soon as the
   overworld is back. *)
let test_looks_often_after_run _ =
  let clock = ref 0. in
  let res, _, _ = meet ~clock Flee [ menu 3; blank; blank; blank; overworld ] in
  let run_press_ms = 1000. in
  assert_that res battle_over;
  assert_that !clock (equal_to ~printer:string_of_float (run_press_ms +. 300.))

(* "wild": "abort": Run at once, then the walk fails with wild_displaced, so
   a replayed stretch is not walked on from where the battle left the player. *)
let test_abort_policy_runs_then_fails _ =
  let res, pressed, lines = meet Abort run_frames in
  assert_that res (is_error_and_holds (equal_to "wild_displaced"));
  assert_that pressed (buttons run_presses);
  logged "wild battle interrupted a replayed stretch: fleeing, then failing."
    lines

(* The Pokémon run from starts the next battle: within 15 s of the flee it is
   fought on the cursor's move, not run from again. *)
let test_battle_soon_after_a_flee_is_fought _ =
  let clock = ref 0. and fled = ref None in
  let res, _, _ = meet ~clock ~fled Flee run_frames in
  assert_that res battle_over;
  ms_after_flee clock 14_000.;
  let res, pressed, lines =
    meet ~clock ~fled Flee ([ menu 0; moves; blank; dialog ] @ back)
  in
  assert_that res battle_over;
  assert_that (first 3 pressed) (buttons turn_presses);
  logged "wild battle again soon after a flee; fighting it off." lines;
  logged "won wild battle in 1 turn(s); back in the overworld." lines

(* [Flee_and_go] runs from every battle, the one right after a flee too. *)
let test_flee_and_go_runs_again_soon_after_a_flee _ =
  let clock = ref 0. and fled = ref None in
  let res, _, _ = meet ~clock ~fled Flee_and_go run_frames in
  assert_that res battle_over;
  ms_after_flee clock 2_000.;
  let res, pressed, lines = meet ~clock ~fled Flee_and_go run_frames in
  assert_that res battle_over;
  assert_that pressed (buttons run_presses);
  logged "wild battle interrupted the walk; fleeing." lines

(* Past the 15 s the battle is another Pokémon's: run from again. *)
let test_battle_long_after_a_flee_is_fled _ =
  let clock = ref 0. and fled = ref None in
  let res, _, _ = meet ~clock ~fled Flee run_frames in
  assert_that res battle_over;
  ms_after_flee clock 15_000.;
  let res, pressed, lines = meet ~clock ~fled Flee run_frames in
  assert_that res battle_over;
  assert_that pressed (buttons run_presses);
  logged "wild battle interrupted the walk; fleeing." lines

(* The last flee is one checkpoint run's: another run's battle is run from,
   whatever its clock reads. *)
let test_another_runs_flee_does_not_count _ =
  let clock = ref 0. in
  let res, _, _ = meet ~clock ~fled:(ref None) Flee run_frames in
  assert_that res battle_over;
  let res, pressed, lines = meet ~clock ~fled:(ref None) Flee run_frames in
  assert_that res battle_over;
  assert_that pressed (buttons run_presses);
  logged "wild battle interrupted the walk; fleeing." lines

(* A [wild_move] walk fights right after another walk's flee: the 15 s rule
   is the flee policy's alone. *)
let test_wild_move_fights_soon_after_a_flee _ =
  let clock = ref 0. and fled = ref None in
  let res, _, _ = meet ~clock ~fled Flee run_frames in
  assert_that res battle_over;
  let res, pressed, lines =
    meet ~clock ~fled (Fight (Some 1))
      [
        menu 0;
        { blank with move = Some 0; until_down = true };
        { blank with move = Some 1 };
        dialog;
        overworld;
      ]
  in
  assert_that res battle_over;
  assert_that (first 4 pressed) (buttons [ "A"; "Down"; "A"; "B" ]);
  logged "wild battle interrupted the walk; fighting." lines

let test_dialog_on_the_walk_gets_a _ =
  let over_overworld = { overworld with dialog = true } in
  let res, pressed, _ = check [ over_overworld; over_overworld; overworld ] in
  assert_that res battle_over;
  assert_that
    (List.filter (fun b -> b <> "wait") pressed)
    (buttons [ "A"; "A" ])

let test_dialog_uses_b _ =
  (* After the attack: the faint text, the exp text, "learn a new move?" and
     its yes/no: B to each, never A. *)
  let res, pressed, _ =
    check [ menu 0; moves; dialog; dialog; dialog; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that (first 6 pressed) (buttons [ "A"; "A"; "B"; "B"; "B"; "B" ]);
  assert_that (List.mem "A" (after 2 pressed)) (equal_to false)

let test_flee_backs_out_of_move_menu _ =
  let res, pressed, _ =
    check
      (attack_turn @ attack_turn @ attack_turn
      @ [ menu 0; moves; menu 3; overworld ])
  in
  assert_that res battle_over;
  assert_that (first three_turns pressed) (buttons (turns 3));
  (* Up to Run on the move menu does nothing: B backs out, then A runs. *)
  assert_that (after three_turns pressed) (buttons [ "Up"; "B"; "A" ])

(* A move the game refuses (no PP left): A on it leaves the move menu up
   until Down moves the cursor on. *)
let refused n = { blank with move = Some n; until_down = true }

(* Move 1 out of PP: after 2 s of A on it the cursor goes Down, and the
   second move wins the battle. *)
let test_refused_move_tries_the_next _ =
  let res, pressed, lines =
    check [ menu 0; refused 0; { blank with move = Some 1 }; dialog; overworld ]
  in
  assert_that res battle_over;
  logged "move slot 0 refused (no PP left?)." lines;
  logged "won wild battle in 1 turn(s); back in the overworld." lines;
  assert_that
    (first 6 (no_waits pressed))
    (buttons [ "A"; "A"; "A"; "Down"; "A"; "B" ])

(* Every move refused: one Down after each of the first three, then the
   battle is fled (B off the move menu, A on Run), about 2 s a move. *)
let test_all_moves_refused_flees _ =
  let res, pressed, lines =
    check
      [ menu 0; refused 0; refused 1; refused 2; refused 3; menu 3; overworld ]
  in
  assert_that res battle_over;
  List.iter
    (fun n ->
      logged (Printf.sprintf "move slot %d refused (no PP left?)." n) lines)
    [ 0; 1; 2; 3 ];
  logged "every move was refused (no PP left?); fleeing." lines;
  assert_that (no_waits pressed)
    (buttons
       [
         "A";
         "A";
         "A";
         "Down";
         "A";
         "A";
         "Down";
         "A";
         "A";
         "Down";
         "A";
         "A";
         "B";
         "A";
       ])

(* A lead with two moves, both refused: Down wraps back to them, and after 4
   Downs with no new move the battle is fled. *)
let test_two_refused_moves_flee _ =
  let res, pressed, lines =
    check
      [
        menu 0;
        refused 0;
        refused 1;
        refused 0;
        refused 1;
        refused 0;
        refused 1;
        menu 3;
        overworld;
      ]
  in
  assert_that res battle_over;
  logged "every move was refused (no PP left?); fleeing." lines;
  assert_that (no_waits pressed)
    (buttons
       [
         "A";
         "A";
         "A";
         "Down";
         "A";
         "A";
         "Down";
         "Down";
         "Down";
         "Down";
         "B";
         "A";
       ])

(* A move menu the reader cannot read, up until B backs out of it. *)
let unread_moves = { blank with until_b = true }

(* 09.04 testing-1 (Scarlet, 2026-12-10): the lead's first move out of PP,
   its greyed row over a light dirt road no row the reader knew, so the move
   menu went unread. Each Fight opened it, B backed out after 5 s and the
   battle menu came back; those returns were counted as turns and the battle
   fled after the third. Backing out chose no move: no turn. Once the menu
   reads, the refused move gives way to the next, which wins in 1 turn. *)
let test_backing_out_of_unread_moves_is_no_turn _ =
  let backout = [ menu 0; unread_moves ] in
  let res, pressed, lines =
    check
      (backout @ backout @ backout
      @ [ menu 0; refused 0; { blank with move = Some 1 }; dialog; overworld ])
  in
  assert_that res battle_over;
  assert_that
    (List.exists (String.ends_with ~suffix:"fleeing.") lines)
    (equal_to false);
  logged "move slot 0 refused (no PP left?)." lines;
  logged "won wild battle in 1 turn(s); back in the overworld." lines;
  assert_that
    (first 6 (no_waits pressed))
    (buttons [ "A"; "B"; "A"; "B"; "A"; "B" ])

(* A move menu that never reads: no turn is ever taken, so the battle is
   fled at the 90 s limit, not after 3 backings out. *)
let test_moves_never_read_flee_at_the_time_limit _ =
  let backout = [ menu 0; unread_moves ] in
  let _, _, lines = check (List.concat (List.init 30 (fun _ -> backout))) in
  logged "wild battle not won within 90 s; fleeing." lines;
  assert_that
    (List.mem "wild battle not won in 3 turns; fleeing." lines)
    (equal_to false)

(* Two turns taken, then a third whose move menu is backed out of twice
   before it reads: still 3 turns, and the third wins. *)
let test_turns_count_moves_taken _ =
  let backout = [ menu 0; unread_moves ] in
  let _, _, lines =
    check
      (attack_turn @ attack_turn @ backout @ backout
      @ [ menu 0; moves; dialog; overworld ])
  in
  logged "won wild battle in 3 turn(s); back in the overworld." lines

(* A walk's [wild_move]: SV puts the move cursor on slot 0 at each wild
   battle's start (Scarlet's lead: Torch Song 0, Flamethrower 1, Tackle 2,
   Snarl 3). On 09.02-09.05 about 10 Lv34 wilds spent all of Torch Song's 10
   PP. [cursor_on n] stays until Down moves the cursor on. *)
let cursor_on n = { blank with move = Some n; until_down = true }
let move_at n = { blank with move = Some n }

(* Down to Flamethrower before the first A: it wins, Torch Song untouched. *)
let test_wild_move_goes_down_to_its_slot _ =
  let res, pressed, lines =
    check ~wild_move:1 [ menu 0; cursor_on 0; move_at 1; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that (first 4 (no_waits pressed)) (buttons [ "A"; "Down"; "A"; "B" ]);
  logged "won wild battle in 1 turn(s); back in the overworld." lines

(* A cursor left below the first move (Snarl, last turn's move): Up. *)
let test_wild_move_goes_up_to_its_slot _ =
  let res, pressed, _ =
    check ~wild_move:1 [ menu 0; move_at 3; move_at 1; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that (first 4 (no_waits pressed)) (buttons [ "A"; "Up"; "A"; "B" ])

(* Flamethrower out of PP too: refused after 2 s of A, then Down to the next
   slot (Tackle), never back up to it. *)
let test_refused_wild_move_falls_back_to_the_next _ =
  let res, pressed, lines =
    check ~wild_move:1
      [ menu 0; cursor_on 0; refused 1; move_at 2; dialog; overworld ]
  in
  assert_that res battle_over;
  logged "move slot 1 refused (no PP left?)." lines;
  assert_that
    (first 7 (no_waits pressed))
    (buttons [ "A"; "Down"; "A"; "A"; "Down"; "A"; "B" ])

(* Every slot from the wild_move to slot 3 refused: Down from slot 3 wraps to the
   boss move in slot 0, which the walk keeps, so the battle is fled instead. *)
let test_wild_rotation_stops_at_slot_3 _ =
  let res, pressed, lines =
    check ~wild_move:1
      [
        menu 0;
        cursor_on 0;
        refused 1;
        refused 2;
        refused 3;
        move_at 0;
        menu 3;
        overworld;
      ]
  in
  assert_that res battle_over;
  logged "every move was refused (no PP left?); fleeing." lines;
  assert_that (no_waits pressed)
    (buttons
       [
         "A";
         "Down";
         "A";
         "A";
         "Down";
         "A";
         "A";
         "Down";
         "A";
         "A";
         "Down";
         "B";
         "A";
       ])

(* Violet's 09.07 testing-7: the battle's opening flash read as
   the move menu on Flamethrower, so its A (which took Fight) started
   Flamethrower's 2 s. The menu opened on Torch Song, Down went back to
   Flamethrower, and it was called refused on sight, with no A on it, and
   Tackle was used on a Ghost. Steering drops the old A: A on Flamethrower. *)
let test_steer_drops_an_earlier_a _ =
  let flash = { blank with move = Some 1; until_a = true } in
  let res, pressed, lines =
    check ~wild_move:1 [ flash; cursor_on 0; move_at 1; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that
    (List.exists (String.ends_with ~suffix:"refused (no PP left?).") lines)
    (equal_to false);
  assert_that (first 4 (no_waits pressed)) (buttons [ "A"; "Down"; "A"; "B" ])

(* Each turn starts on the walk's move again. *)
let test_wild_move_holds_every_turn _ =
  let turn = [ menu 0; cursor_on 0; move_at 1; dialog ] in
  let res, pressed, lines = check ~wild_move:1 (turn @ turn @ [ overworld ]) in
  assert_that res battle_over;
  logged "won wild battle in 2 turn(s); back in the overworld." lines;
  assert_that
    (first 8 (no_waits pressed))
    (buttons [ "A"; "Down"; "A"; "B"; "A"; "Down"; "A"; "B" ])

(* A lead with 2 moves and a [wild_move] of 3: the cursor wraps between them,
   so after 4 presses A goes on the cursor's move. *)
let test_missing_wild_move_gives_up_after_four_presses _ =
  let res, pressed, _ =
    check ~wild_move:3
      [
        menu 0;
        move_at 0;
        move_at 1;
        move_at 0;
        move_at 1;
        move_at 0;
        dialog;
        overworld;
      ]
  in
  assert_that res battle_over;
  assert_that
    (first 7 (no_waits pressed))
    (buttons [ "A"; "Down"; "Down"; "Down"; "Down"; "A"; "B" ])

let unknown = List.init 20 (fun _ -> blank)

(* A move menu the reader misses (04.01 testing-5): after 5 s of a screen no
   reader knows, B backs out to the battle menu, read again. *)
let test_unknown_screen_gets_b _ =
  let res, pressed, _ = check ((menu 0 :: unknown) @ [ overworld ]) in
  assert_that res battle_over;
  assert_that (first 2 (no_waits pressed)) (buttons [ "A"; "B" ]);
  assert_that
    (List.length (List.filter (fun b -> b = "wait") pressed))
    (ge (module Int_ord) 12)

let test_flee_backs_out_of_unknown_screen _ =
  let res, pressed, _ =
    check
      (attack_turn @ attack_turn @ attack_turn @ (menu 0 :: unknown)
      @ [ menu 3; overworld ])
  in
  assert_that res battle_over;
  assert_that
    (no_waits (after three_turns pressed))
    (buttons [ "Up"; "B"; "A" ])

(* 09.06 testing-2: a wild Golduck knocks the lead out and the game asks
   "send in the next Pokémon / Run" with the first lit. B does not leave it;
   once the screen has been unknown for 5 s, Down to Run, a look, A, then B
   through "Got away safely!". *)
let faint_prompt =
  [
    { blank with prompt = Some 0; until_down = true };
    { blank with prompt = Some 1; until_a = true };
  ]

(* Back in the overworld after a faint, the lead is Auto Healed: X,
   the cursor to the lead's card, Minus, the card read with HP, B out. *)
let main_menu = { blank with menu_open = true }

let auto_heal =
  [ main_menu; { main_menu with lead_card = Standing }; overworld ]

let heal_presses = [ "X"; "lead card"; "Minus"; "B" ]

let test_fainted_lead_runs_from_prompt _ =
  let res, pressed, lines =
    check ((menu 0 :: moves :: faint_prompt) @ [ dialog; overworld ] @ auto_heal)
  in
  assert_that res battle_over;
  assert_that (no_waits pressed)
    (buttons ([ "A"; "A"; "Down"; "A"; "B" ] @ heal_presses));
  logged "fled wild battle; back in the overworld." lines;
  logged "the lead's card shows HP after Auto Heal." lines

(* Violet's 09.03 (2026-12-10): no Revive in the Bag, so the lead's card
   still shows the fainted bar after Minus: the walk fails at once, the menu
   still open, instead of riding on with a weaker lead. *)
let test_fainted_lead_not_healed_fails _ =
  let still_fainted = { main_menu with lead_card = Fainted } in
  let res, pressed, _ =
    check
      ((menu 0 :: moves :: faint_prompt)
      @ [ dialog; overworld; main_menu; still_fainted ])
  in
  assert_that res (is_error_and_holds (equal_to "lead_fainted"));
  assert_that (no_waits pressed)
    (buttons [ "A"; "A"; "Down"; "A"; "B"; "X"; "lead card"; "Minus" ])

(* A dialog after Minus (the items used) gets B; the card is read on the menu
   under it. *)
let test_auto_heal_dialog_gets_b _ =
  let res, pressed, _ =
    check
      ((menu 0 :: moves :: faint_prompt)
      @ [
          dialog;
          overworld;
          main_menu;
          { blank with dialog = true };
          { main_menu with lead_card = Standing };
          overworld;
        ])
  in
  assert_that res battle_over;
  assert_that
    (after 5 (no_waits pressed))
    (buttons [ "X"; "lead card"; "Minus"; "B"; "B" ])

(* If the main menu closes between read_screen and read_lead_card, Auto Heal
   does not press B or trust the closed frame: it re-opens the menu with X and
   checks the lead card again. *)
let test_auto_heal_reopens_closed_menu _ =
  let closed = ref true and show_overworld = ref false in
  let steps, pressed, lines =
    fake_game_steps
      ((menu 0 :: moves :: faint_prompt)
      @ [
          dialog;
          overworld;
          main_menu;
          main_menu;
          { main_menu with lead_card = Standing };
          overworld;
        ])
  in
  let base_read = steps.auto_heal.menu.read_screen in
  let read_screen () =
    if !show_overworld then (
      show_overworld := false;
      { (base_read ()) with overworld = true; menu_open = false })
    else base_read ()
  in
  let read_lead_card () =
    if !closed then (
      closed := false;
      show_overworld := true;
      Sv_walk.Lead_auto_heal.Menu_closed)
    else steps.auto_heal.read_lead_card ()
  in
  let steps =
    {
      steps with
      auto_heal =
        {
          steps.auto_heal with
          menu = { steps.auto_heal.menu with read_screen };
          read_lead_card;
        };
    }
  in
  let res =
    WB.check_interrupt steps ~wild:(Fight None) ~ride:false ~expect_talk:false
      ()
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res battle_over;
  assert_that
    (after 5 (no_waits (pressed ())))
    (buttons [ "X"; "lead card"; "Minus"; "X"; "B" ]);
  logged "the main menu closed before the lead's card was read." (lines ())

(* Violet's 09.04 (2026-12-10): the last able member fainted, and the
   battle's black screen showed "You hurry to the Pokémon Center..." in a
   person's grey box, then the nurse's line at the counter. The fight fails
   [blacked_out] at once, not taking the Center for a win. *)
let blackout_line = { blank with dialog = true; grey = true }

let test_blackout_fails_the_fight _ =
  let res, pressed, _ =
    check [ menu 0; moves; blank; blackout_line; overworld ]
  in
  assert_that res (is_error_and_holds (equal_to "blacked_out"));
  assert_that (no_waits pressed) (buttons [ "A"; "A" ])

let test_blackout_fails_the_flee _ =
  let res, _, _ =
    check
      (attack_turn @ attack_turn @ attack_turn
      @ [ menu 0; menu 3; blackout_line; overworld ])
  in
  assert_that res (is_error_and_holds (equal_to "blacked_out"))

(* A walk that runs from its battles, its lead knocked out as it runs: the
   prompt shows only with another Pokémon able to battle, so the walk goes on
   with that one, no main menu opened. [flee_faint] is that battle, the wild's
   turn after a Run that failed. *)
let flee_faint = (menu 3 :: faint_prompt) @ [ dialog; overworld ]
let flee_faint_presses = [ "A"; "Down"; "A"; "B" ]
let goes_on = "the lead fainted; going on with the next Pokémon."

let test_flee_and_go_goes_on_after_a_faint _ =
  let res, pressed, lines = meet Flee_and_go flee_faint in
  assert_that res battle_over;
  assert_that pressed (buttons flee_faint_presses);
  logged goes_on lines

let test_flee_goes_on_after_a_faint _ =
  let res, pressed, lines = meet Flee flee_faint in
  assert_that res battle_over;
  assert_that pressed (buttons flee_faint_presses);
  logged goes_on lines

(* Area Zero, 2026-12-29: two Runs fail, the wild Espeon attacking after each,
   its second attack knocks the lead out, and the Run on the prompt gets away
   34 s after the battle menu first showed. *)
let test_flee_outlasts_failed_runs_and_a_faint _ =
  let scene = List.init 75 (fun _ -> blank) in
  let failed_run = [ menu 0; menu 3; dialog ] @ scene in
  let clock = ref 0. in
  let res, _, lines =
    meet ~clock Flee_and_go
      (failed_run @ failed_run @ scene @ faint_prompt @ [ dialog ] @ scene
     @ [ overworld ])
  in
  assert_that res battle_over;
  assert_that !clock (gt (module Float_ord) 30_000.);
  logged goes_on lines

(* The battle after the faint opens with the next Pokémon: run from as any
   other, and gone on from again when that one faints too. *)
let test_battles_after_a_faint_are_fled _ =
  let clock = ref 0. and fled = ref None in
  let res, _, _ = meet ~clock ~fled Flee_and_go flee_faint in
  assert_that res battle_over;
  let res, pressed, _ = meet ~clock ~fled Flee_and_go run_frames in
  assert_that res battle_over;
  assert_that pressed (buttons run_presses);
  let res, pressed, _ = meet ~clock ~fled Flee_and_go flee_faint in
  assert_that res battle_over;
  assert_that pressed (buttons flee_faint_presses)

(* The battle a [Flee] walk fights off soon after a flee: a lead that faints
   in it is not healed either. *)
let test_flee_walks_fought_battle_goes_on_after_a_faint _ =
  let clock = ref 0. and fled = ref None in
  let res, _, _ = meet ~clock ~fled Flee run_frames in
  assert_that res battle_over;
  let res, pressed, lines =
    meet ~clock ~fled Flee
      ((menu 0 :: moves :: faint_prompt) @ [ dialog; overworld ])
  in
  assert_that res battle_over;
  assert_that pressed (buttons [ "A"; "A"; "Down"; "A"; "B" ]);
  logged goes_on lines

(* An aborting walk is about to fail, so its fainted lead is not healed. *)
let test_abort_does_not_heal_a_faint _ =
  let res, pressed, _ = meet Abort flee_faint in
  assert_that res (is_error_and_holds (equal_to "wild_displaced"));
  assert_that pressed (buttons flee_faint_presses)

(* No Pokémon left: no prompt, the blackout's line, and the walk fails. *)
let test_flee_and_go_blackout_fails _ =
  let res, pressed, _ =
    meet Flee_and_go [ menu 3; blank; blackout_line; overworld ]
  in
  assert_that res (is_error_and_holds (equal_to "blacked_out"));
  assert_that pressed (buttons [ "A" ])

(* The prompt waits 5 s on a screen no reader knows before it is read, as B
   would. *)
let test_prompt_read_after_unknown_wait _ =
  let _, pressed, _ =
    check ((menu 0 :: moves :: faint_prompt) @ [ dialog; overworld ] @ auto_heal)
  in
  let rec until_down = function
    | [] | "Down" :: _ -> []
    | b :: rest -> b :: until_down rest
  in
  assert_that
    (List.length (List.filter (fun b -> b = "wait") (until_down pressed)))
    (ge (module Int_ord) 12)

(* Run already lit: A alone. *)
let test_prompt_on_run_gets_a _ =
  let on_run = { blank with prompt = Some 1; until_a = true } in
  let res, pressed, _ =
    check ([ menu 0; moves; on_run; dialog; overworld ] @ auto_heal)
  in
  assert_that res battle_over;
  assert_that (no_waits pressed)
    (buttons ([ "A"; "A"; "A"; "B" ] @ heal_presses))

(* The lead faints while a flee goes on (a Run that failed, the wild's turn):
   the flee chooses Run on the prompt too. *)
let test_flee_runs_from_prompt _ =
  let res, pressed, _ =
    check
      (attack_turn @ attack_turn @ attack_turn @ (menu 0 :: faint_prompt)
     @ [ dialog; overworld ] @ auto_heal)
  in
  assert_that res battle_over;
  assert_that
    (no_waits (after three_turns pressed))
    (buttons ([ "Up"; "Down"; "A"; "B" ] @ heal_presses))

let test_call_is_gone_through_with_b _ =
  let res, pressed, lines =
    check ~ride:true (List.init 80 (fun _ -> dialog) @ [ overworld ])
  in
  assert_that res battle_over;
  assert_that
    (List.for_all (fun b -> b = "B" || b = "A" || b = "wait") pressed)
    (equal_to true);
  logged
    "a call interrupted the walk; going through it with B (A every third \
     press, for a forced choice)."
    lines

(* A talk's forced choice that B cannot close (Clive's question on the ride to
   the Ruchbah base's gate): an A in the call's presses takes its top row. *)
let test_call_choice_is_answered_with_a _ =
  let choice = { dialog with until_a = true } in
  let res, _, _ =
    check ~ride:true (List.init 40 (fun _ -> dialog) @ [ choice; overworld ])
  in
  assert_that res battle_over

(* After 3 turns not won, every Run says "Can't escape!" and brings the menu
   back; the third return fights on with Tackle (move 2). *)
let trapped_flee =
  let move n = { blank with move = Some n } in
  attack_turn @ attack_turn @ attack_turn
  @ [ menu 3; dialog; menu 3; dialog; menu 3; dialog; menu 3 ]
  @ [ menu 0; move 0; move 1; move 2; dialog; overworld ]

let test_trapped_flee_ends_the_battle _ =
  let res, _, _ = check trapped_flee in
  assert_that res battle_over

(* Three Runs (A on Run, B on "Can't escape!"), then the fight. *)
let three_runs = 6

let test_trapped_flee_runs_three_times _ =
  let _, pressed, _ = check trapped_flee in
  assert_that
    (first three_runs (after three_turns pressed))
    (buttons [ "A"; "B"; "A"; "B"; "A"; "B" ])

let test_trapped_flee_fights_with_tackle _ =
  let _, pressed, _ = check trapped_flee in
  assert_that
    (after (three_turns + three_runs) pressed)
    (buttons [ "Up"; "A"; "Down"; "Down"; "A"; "B" ])

let clear frames =
  let steps, pressed, _ = fake_game_steps frames in
  let res =
    WB.clear steps
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, pressed ())

let test_clear_ends_a_battle_that_blocks_the_save _ =
  let res, pressed = clear [ blank; menu 0; moves; dialog; overworld ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (first 4 pressed) (buttons [ "B"; "A"; "A"; "B" ])

let test_clear_with_no_battle_fails _ =
  let res, _ = clear [ overworld ] in
  assert_that res (is_error_and_holds (equal_to "no_wild_battle"))

(* A target choice left open as the battle began reads as no menu: the
   fight's B on an unknown screen backs out to the command menu. *)
let test_submenu_after_interrupt_gets_b _ =
  let target_choice = { blank with until_b = true } in
  let res, pressed, _ =
    check ~ride:true [ target_choice; menu 0; moves; blank; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that (first 3 (no_waits pressed)) (buttons [ "B"; "A"; "A" ])

let test_no_menu_ever_fails _ =
  let res, _, _ = check ~ride:true [ blank ] in
  assert_that res (is_error_and_holds (equal_to "flee_failed"))

let () =
  run_test_tt_main
    ("Sv_walk.Walk_wild_battle"
    >::: [
           "one attack wins the battle" >:: test_wins_in_one_turn;
           "a move's flash over the radar is not the overworld"
           >:: test_move_flash_is_not_the_overworld;
           "a fade to the battle is not the talk"
           >:: test_fade_to_battle_is_not_the_talk;
           "a teal box with no battle is the talk at the deadline"
           >:: test_teal_box_is_the_talk_at_the_deadline;
           "a battle's intro on a walk to a talk is fought, not the talk"
           >:: test_battle_intro_is_not_the_talk;
           "a long fade to the battle (99.80) is not the talk"
           >:: test_long_fade_is_not_the_talk;
           "a talk's dialog on a walk to a talk is the talk"
           >:: test_talk_dialog_is_the_talk;
           "a dialog band over grass that goes is not the talk"
           >:: test_grass_band_is_not_the_talk;
           "a talk over the overworld that holds is the talk"
           >:: test_talk_over_overworld_holds;
           "a dialog after the win gets A until quiet"
           >:: test_dialog_after_win_gets_a;
           "a new battle's menu after the win ends the clearing"
           >:: test_new_battle_after_win_ends_the_clearing;
           "an evolution after the win runs with A, never B"
           >:: test_evolution_after_win_runs;
           "a move to learn after the win is declined"
           >:: test_learn_prompt_after_win_declined;
           "three turns not won fall back to fleeing"
           >:: test_flees_after_three_turns;
           "dialog after the attack gets B, never A" >:: test_dialog_uses_b;
           "a dialog over the overworld on the walk gets A"
           >:: test_dialog_on_the_walk_gets_a;
           "a late evolution after the win does not start the talk"
           >:: test_late_evolution_is_not_the_talk;
           "no dialog after the win: the walk resumes after 3 s"
           >:: test_no_dialog_resumes_after_3_s;
           "a late dialog on the resumed walk gets A"
           >:: test_late_dialog_on_the_resumed_walk_gets_a;
           "a late evolution scene on the resumed walk runs, not cancelled"
           >:: test_late_evolution_scene_on_the_walk_runs;
           "a flee backs out of the move menu with B"
           >:: test_flee_backs_out_of_move_menu;
           "a refused move tries the next slot"
           >:: test_refused_move_tries_the_next;
           "all moves refused flee the battle" >:: test_all_moves_refused_flees;
           "an evolution's move: B on its choice"
           >:: test_evolution_move_kept_out;
           "an evolution's list to forget from: left with B"
           >:: test_forget_list_left_with_b;
           "two moves refused flee the battle" >:: test_two_refused_moves_flee;
           "a walk's wild_move: Down to its slot before A"
           >:: test_wild_move_goes_down_to_its_slot;
           "a walk's wild_move: Up to its slot before A"
           >:: test_wild_move_goes_up_to_its_slot;
           "a refused wild_move falls back to the next slot"
           >:: test_refused_wild_move_falls_back_to_the_next;
           "the wild rotation stops at slot 3, never wraps below it"
           >:: test_wild_rotation_stops_at_slot_3;
           "steering to the wild_move drops an earlier A on it"
           >:: test_steer_drops_an_earlier_a;
           "a walk's wild_move holds every turn"
           >:: test_wild_move_holds_every_turn;
           "a wild_move the lead lacks gives up after 4 presses"
           >:: test_missing_wild_move_gives_up_after_four_presses;
           "a screen no reader knows gets B after 5 s"
           >:: test_unknown_screen_gets_b;
           "backing out of an unread move menu is no turn (09.04)"
           >:: test_backing_out_of_unread_moves_is_no_turn;
           "a move menu never read flees at the time limit"
           >:: test_moves_never_read_flee_at_the_time_limit;
           "turns count moves taken, not menus backed out of"
           >:: test_turns_count_moves_taken;
           "a flee backs out of a screen no reader knows"
           >:: test_flee_backs_out_of_unknown_screen;
           "a fainted lead runs from the next-Pokémon prompt"
           >:: test_fainted_lead_runs_from_prompt;
           "the prompt is read after the unknown screen's wait"
           >:: test_prompt_read_after_unknown_wait;
           "Run already lit on the prompt gets A" >:: test_prompt_on_run_gets_a;
           "a flee runs from the next-Pokémon prompt"
           >:: test_flee_runs_from_prompt;
           "a fainted lead not revived by Auto Heal fails the walk"
           >:: test_fainted_lead_not_healed_fails;
           "flee_and_go: a fainted lead does not stop the walk"
           >:: test_flee_and_go_goes_on_after_a_faint;
           "flee_and_go: two failed Runs and a faint take over 30 s"
           >:: test_flee_outlasts_failed_runs_and_a_faint;
           "flee: a fainted lead does not stop the walk"
           >:: test_flee_goes_on_after_a_faint;
           "flee_and_go: the battles after a faint are fled"
           >:: test_battles_after_a_faint_are_fled;
           "flee: a faint in a battle fought off does not stop the walk"
           >:: test_flee_walks_fought_battle_goes_on_after_a_faint;
           "abort: a fainted lead is not healed before the failure"
           >:: test_abort_does_not_heal_a_faint;
           "flee_and_go: a blackout fails at once"
           >:: test_flee_and_go_blackout_fails;
           "a dialog after Auto Heal gets B" >:: test_auto_heal_dialog_gets_b;
           "Auto Heal re-opens the menu if it closed before reading the lead"
           >:: test_auto_heal_reopens_closed_menu;
           "a blackout fails the fight at once"
           >:: test_blackout_fails_the_fight;
           "a blackout fails the flee at once" >:: test_blackout_fails_the_flee;
           "clear ends a battle that blocks the save"
           >:: test_clear_ends_a_battle_that_blocks_the_save;
           "clear with no battle fails" >:: test_clear_with_no_battle_fails;
           "a submenu after the interrupt gets B back to the menu"
           >:: test_submenu_after_interrupt_gets_b;
           "a screen that never shows a menu fails" >:: test_no_menu_ever_fails;
           "a call on a ride is gone through with B"
           >:: test_call_is_gone_through_with_b;
           "a talk's forced choice in a call is answered with A"
           >:: test_call_choice_is_answered_with_a;
           "a trapped flee ends the battle"
           >:: test_trapped_flee_ends_the_battle;
           "a trapped flee runs three times"
           >:: test_trapped_flee_runs_three_times;
           "a trapped flee fights on with Tackle"
           >:: test_trapped_flee_fights_with_tackle;
           "looks often after Run" >:: test_looks_often_after_run;
           "wild flee: Run at once" >:: test_flee_policy_runs_at_once;
           "wild abort: Run, then fail" >:: test_abort_policy_runs_then_fails;
           "wild flee: a battle within 15 s of a flee is fought"
           >:: test_battle_soon_after_a_flee_is_fought;
           "wild flee: a battle 15 s after a flee is fled"
           >:: test_battle_long_after_a_flee_is_fled;
           "flee_and_go runs again soon after a flee"
           >:: test_flee_and_go_runs_again_soon_after_a_flee;
           "wild flee: another checkpoint run's flee does not count"
           >:: test_another_runs_flee_does_not_count;
           "a wild_move fights soon after another walk's flee"
           >:: test_wild_move_fights_soon_after_a_flee;
         ])
