(* Sv_actions.Battle_steps & Trainer_battle: verifies scripted trainer battle
   execution over SV's Battle_menu / Battle_move_menu / Battle_party_menu /
   Overworld probes, including:
   - normal move selection and battle completion;
   - disabled move that backs out to the action menu returning [Refused] and
     rotating to the next fallback move slot (regression for Venonat Disable);
   - forced switch-in on faint selecting party slot 1;
   - an evolution scene after the battle let run with A, never B
     (Battle_level_up_steps through Pokemon_battle.Level_up);
   - Titan_battle's live steps: a phase that ends at the talk inside the
     battle, "Use next Pokemon?" answered Yes, and the talk cleared with A
     until the battle menu.

   Fakes: [run_scripted] handles [Effects] ([Submit], [Read], [Now],
   [Add_probes], [Clear_probes]) with an in-memory screen state machine,
   standing in for the live Switch daemon. *)

open OUnit2
open Matchers
open Sv_actions
module B = Pokemon_battle.Battle

let stats (r, g, b) sd : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sd; g = sd; b = sd } }

let yellow = stats (245.0, 205.0, 10.0) 5.0
let navy = stats (40.0, 62.0, 82.0) 2.0

let overworld_m : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ("sv.overworld_ball", Wire.Color_count { fraction = 0.135; mean = None });
      ];
  }

let menu_m prefix count selected : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.init count (fun i ->
          ( Printf.sprintf "%s.%d" prefix i,
            if i = selected then yellow else navy ));
  }

let battle_menu_m slot = menu_m "sv.battle_menu" 4 slot
let move_menu_m slot = menu_m "sv.battle_move_menu" 4 slot
let party_menu_m slot = menu_m "sv.battle_party_menu" 6 slot
let blank_m : Effects.measurements = { seq = 1; t_ms = 0.; probes = [] }
let green_hp = stats (39.0, 215.0, 36.0) 2.0
let yellow_hp = stats (247.0, 153.0, 11.0) 2.0
let red_hp = stats (169.0, 74.0, 83.0) 2.0

let with_hp hp (m : Effects.measurements) =
  { m with probes = ("sv.battle_hp_left", hp) :: m.probes }

let run_scripted ~on_submit ~current_frame f =
  let clock = ref 0. in
  let seq = ref 0 in
  let effc : type a.
      a Effect.t -> ((a, 'b) Effect.Deep.continuation -> 'b) option = function
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !clock)
    | Effects.Subscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | Effects.Unsubscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | Effects.Submit cmds ->
        Some
          (fun k ->
            clock := !clock +. 100.;
            on_submit cmds;
            Effect.Deep.continue k
              { Wire.batch_id = "1"; seq = !seq; t_ms = !clock })
    | Effects.Read ->
        Some
          (fun k ->
            incr seq;
            let m = current_frame () in
            Effect.Deep.continue k (Some { m with seq = !seq; t_ms = !clock }))
    | Effects.Await (pred, _) ->
        Some
          (fun k ->
            incr seq;
            let m = { (current_frame ()) with seq = !seq; t_ms = !clock } in
            let res = if pred m then Effects.Holds m else Effects.Timeout in
            Effect.Deep.continue k res)
    | _ -> None
  in
  Effect.Deep.try_with f () { effc }

let first_button = function
  | [ Wire.Press { buttons = b :: _; _ } ] -> Some b
  | _ -> None

(* A move menu whose [refused] slot is turned down (A, then B back to the
   action menu) and any other slot ends the battle; the slots pressed, in order.
*)
let slots_used ?moves ~refused () =
  let state = ref `Battle_menu in
  let move_cursor = ref 0 in
  let used_slots = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A ->
        move_cursor := 0;
        state := `Move_menu
    | `Move_menu, Some Wire.Down -> move_cursor := min 3 (!move_cursor + 1)
    | `Move_menu, Some Wire.Up -> move_cursor := max 0 (!move_cursor - 1)
    | `Move_menu, Some Wire.A ->
        used_slots := !move_cursor :: !used_slots;
        if !move_cursor = refused then state := `Disabled_msg
        else state := `Overworld
    | `Disabled_msg, Some Wire.B -> state := `Battle_menu
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m !move_cursor
    | `Disabled_msg -> blank_m
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ?moves ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  List.rev !used_slots

(* One attack from the action menu ends the battle; [ball] puts the wild
   ball button's X under the menu (its search scoring 0.0, as on 05.20
   testing-15's wild Glimmet). The battle is run with the button's template. *)
let one_attack_battle ~ball =
  let state = ref `Battle_menu in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Overworld
    | _ -> ()
  in
  let x_mark (m : Effects.measurements) =
    let score = if ball then 0.0 else 0.13 in
    {
      m with
      probes =
        ( "sv.wild_ball_button",
          Wire.Template_match { score; x = 0.49; y = 0.86 } )
        :: m.probes;
    }
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> x_mark (battle_menu_m 0)
    | `Move_menu -> move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~wild_template:"wild-x" ~picture ~log:ignore ())
  in
  (res, !state)

(* A wild battle met where the trainer's was due is fought to the overworld,
   then fails: never taken for the trainer's. *)
let test_wild_battle_fought_then_fails _ =
  let res, state = one_attack_battle ~ball:true in
  assert_that (state = `Overworld) (equal_to true);
  assert_that res (is_error_and_holds (contains_substring "a wild one"))

(* No ball button under the menu: the trainer's battle, as before. *)
let test_no_ball_button_is_the_trainers _ =
  let res, _ = one_attack_battle ~ball:false in
  assert_that res (equal_to (Ok ()))

(* Simulates Venonat disabling slot 0: slot 2 is next and ends the battle. *)
let test_disabled_move_backs_out_and_rotates _ =
  assert_that (slots_used ~refused:0 ()) (equal_to [ 0; 2 ])

(* A plan's moves [3; 1]: slot 3 first, slot 1 once it is refused. *)
let test_plan_moves_in_order _ =
  assert_that (slots_used ~moves:[ 3; 1 ] ~refused:3 ()) (equal_to [ 3; 1 ])

(* Simulates forced switch-in on faint: party menu appears at slot 0, steps to
   slot 1, confirms, then battle finishes in overworld. *)
let test_forced_switch_in _ =
  let state = ref `Party_menu in
  let party_cursor = ref 0 in
  let confirmed_slot = ref (-1) in
  let a_count = ref 0 in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Party_menu, Some Wire.Down -> party_cursor := min 5 (!party_cursor + 1)
    | `Party_menu, Some Wire.Up -> party_cursor := max 0 (!party_cursor - 1)
    | `Party_menu, Some Wire.A ->
        incr a_count;
        if !a_count >= 2 then (
          confirmed_slot := !party_cursor;
          state := `Overworld)
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Party_menu -> party_menu_m !party_cursor
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !confirmed_slot (equal_to ~printer:string_of_int 1)

(* Simulates low HP triggering a Potion from Bag before attacking on the next
   action menu: first A opens "Use this item", second A enters the party
   column, third A applies the Potion. *)
let test_heals_when_hp_low _ =
  let state = ref `Battle_menu in
  let menu_cursor = ref 0 in
  let hp = ref yellow_hp in
  let healed = ref false in
  let attacked = ref false in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.Down -> menu_cursor := min 3 (!menu_cursor + 1)
    | `Battle_menu, Some Wire.Up -> menu_cursor := max 0 (!menu_cursor - 1)
    | `Battle_menu, Some Wire.A when !menu_cursor = 2 -> state := `Bag
    | `Battle_menu, Some Wire.A when !menu_cursor = 0 -> state := `Move_menu
    | `Bag, Some Wire.A -> state := `Bag_submenu
    | `Bag_submenu, Some Wire.A -> state := `Party_menu
    | `Party_menu, Some Wire.A ->
        healed := true;
        hp := green_hp;
        menu_cursor := 0;
        state := `Battle_menu
    | `Move_menu, Some Wire.A ->
        attacked := true;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> with_hp !hp (battle_menu_m !menu_cursor)
    | `Bag -> blank_m
    | `Bag_submenu | `Party_menu -> party_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~heal_max_uses:5 ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !healed (equal_to ~printer:string_of_bool true);
  assert_that !attacked (equal_to ~printer:string_of_bool true)

(* Simulates an arena intro pan falsely matching the overworld probe before
   Turn 1 starts: next_event must ignore overworld until a battle or party
   menu has been seen. *)
let test_ignores_overworld_before_first_menu _ =
  let state = ref `Intro_pan in
  let intro_b = ref 0 in
  let attacked = ref false in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Intro_pan, Some Wire.B ->
        incr intro_b;
        if !intro_b >= 2 then state := `Battle_menu
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        attacked := true;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Intro_pan | `Overworld -> overworld_m
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !attacked (equal_to ~printer:string_of_bool true)

(* A stray A left the move list open before the first action menu: B backs
   out to the action menu, which then attacks. *)
let test_backs_out_of_an_open_move_list _ =
  let state = ref `Stray_move_menu in
  let backed_out = ref false in
  let attacked = ref false in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Stray_move_menu, Some Wire.B ->
        backed_out := true;
        state := `Battle_menu
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        attacked := true;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Stray_move_menu | `Move_menu -> move_menu_m 0
    | `Battle_menu -> battle_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~confirm_intro:true ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !backed_out (equal_to ~printer:string_of_bool true);
  assert_that !attacked (equal_to ~printer:string_of_bool true)

(* Simulates empty Medicine pocket: pressing A in Bag never opens party menu,
   so battle steps back out with B and fall through to attacking. *)
let test_heal_unavailable_falls_through _ =
  let state = ref `Battle_menu in
  let menu_cursor = ref 0 in
  let attacked = ref false in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.Down -> menu_cursor := min 3 (!menu_cursor + 1)
    | `Battle_menu, Some Wire.Up -> menu_cursor := max 0 (!menu_cursor - 1)
    | `Battle_menu, Some Wire.A when !menu_cursor = 2 -> state := `Bag
    | `Battle_menu, Some Wire.A when !menu_cursor = 0 -> state := `Move_menu
    | `Bag, Some Wire.B ->
        menu_cursor := 2;
        state := `Battle_menu
    | `Move_menu, Some Wire.A ->
        attacked := true;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> with_hp red_hp (battle_menu_m !menu_cursor)
    | `Bag -> blank_m
    | `Move_menu -> move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~heal_max_uses:5 ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !attacked (equal_to ~printer:string_of_bool true)

(* Simulates terastallize:true over two turns: presses R before A on turn 1
   and does not press R again on turn 2. *)
let test_terastallizes_once_on_turn_1 _ =
  let state = ref `Battle_menu in
  let attacks = ref 0 in
  let anim_b = ref 0 in
  let move_buttons = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.R -> move_buttons := "R" :: !move_buttons
    | `Move_menu, Some Wire.A ->
        move_buttons := "A" :: !move_buttons;
        incr attacks;
        state := if !attacks = 1 then `Animating else `Overworld
    | `Animating, Some Wire.B ->
        incr anim_b;
        if !anim_b >= 2 then state := `Battle_menu
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Animating -> blank_m
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~terastallize:true ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that (List.rev !move_buttons)
    (equal_to ~printer:(String.concat ", ") [ "R"; "A"; "A" ])

(* Simulates a single blank camera-cut/fade frame during step_cursor on the
   move menu: step_cursor retries briefly instead of refusing slot 0. *)
let test_move_cursor_survives_single_none_frame _ =
  let state = ref `Battle_menu in
  let move_reads = ref 0 in
  let used_slots = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        used_slots := 0 :: !used_slots;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu ->
        incr move_reads;
        if !move_reads = 2 then blank_m else move_menu_m 0
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that (List.rev !used_slots) (equal_to [ 0 ])

(* Simulates a single-frame Battle_party_menu yellow flash during a Terastallize
   animation: Switch_in debounce waits settle_ms, re-reads a blank frame, and
   retries instead of switching the active Pokemon out. *)
let test_switch_in_debounce_ignores_single_frame_flash _ =
  let state = ref `Battle_menu in
  let attacks = ref 0 in
  let flash_reads = ref 0 in
  let anim_b = ref 0 in
  let switched = ref false in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        incr attacks;
        state := if !attacks = 1 then `Tera_flash else `Overworld
    | `Tera_flash, Some Wire.A -> switched := true
    | `Tera_flash, Some Wire.B ->
        incr anim_b;
        if !anim_b >= 2 then state := `Battle_menu
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Tera_flash ->
        incr flash_reads;
        if !flash_reads = 1 then party_menu_m 0 else blank_m
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that !switched (equal_to ~printer:string_of_bool false);
  assert_that !attacks (equal_to ~printer:string_of_int 2)

(* Simulates an A-only Gym Victory photo card after the battle: next_event
   presses B for the first 65 s, then switches to A so the card advances to the
   overworld. *)
let test_post_battle_presses_a_after_65s _ =
  let state = ref `Battle_menu in
  let b_during_card = ref 0 in
  let a_during_card = ref 0 in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Victory_card
    | `Victory_card, Some Wire.B -> incr b_during_card
    | `Victory_card, Some Wire.A ->
        incr a_during_card;
        state := `Overworld
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Victory_card -> blank_m
    | `Overworld -> overworld_m
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:ignore ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that (!b_during_card >= 650) (equal_to ~printer:string_of_bool true);
  assert_that !a_during_card (equal_to ~printer:string_of_int 1)

(* A Titan's talk: a teal dialog box, printing, then with its arrow. *)
let talk_m ~arrow : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ("sv.dialog_band", stats (20.0, 40.0, 45.0) 0.5);
        ( "sv.dialog_arrow",
          Wire.Color_count
            { fraction = (if arrow then 0.17 else 0.); mean = None } );
      ];
  }

(* "Use next Pokemon?" with Yes highlighted. *)
let use_next_m : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [ ("sv.yes_row", yellow); ("sv.no_row", stats (242.0, 242.0, 242.0) 1.0) ];
  }

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* The black court after a battle: every party-row and action-menu box at the
   loss's measured black (21 summed, no spread), each made [shade] of it, plus
   [extra] probes on top. *)
let black_m ?(shade = fun (c : float) -> c) extra : Effects.measurements =
  let box = stats (shade 7.0, shade 7.0, shade 7.0) 0.0 in
  {
    seq = 1;
    t_ms = 0.;
    probes =
      extra
      @ List.init 6 (fun i -> (Printf.sprintf "sv.battle_party_menu.%d" i, box))
      @ List.init 4 (fun i -> (Printf.sprintf "sv.battle_menu.%d" i, box));
  }

(* The loss line on the black screen: a person's light grey box, printing. *)
let loss_line = [ ("sv.dialog_band", stats (242.0, 242.0, 242.0) 0.0) ]

(* One attack, then [after] frames for [ms_each] of clock each (past the
   move's 3.2 s refusal check), then the overworld; the battle's result. *)
let battle_then ?(ms_each = 4_000) after =
  let state = ref `Battle_menu in
  let since = ref 0. in
  let rest = ref after in
  let clock = ref 0. in
  let on_submit cmds =
    clock := !clock +. 100.;
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A ->
        since := !clock;
        state := `After
    | _ -> ()
  in
  let rec current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `After -> (
        match !rest with
        | [] -> overworld_m
        | m :: tl ->
            if !clock -. !since >= float_of_int ms_each then (
              since := !clock;
              rest := tl;
              current_frame ())
            else m)
  in
  run_scripted ~on_submit ~current_frame (fun () ->
      Trainer_battle.run ~picture ~log:ignore ())

(* A loss: the fade to black, the loss line on black, black again, then the
   overworld at the Pokecenter. The overworld is not taken for a won battle.
   The black reads the same at 0.9x and 1.1x brightness, every channel +12 and
   10% contrast toward grey. *)
let test_loss_fails_the_battle _ =
  List.iter
    (fun shade ->
      let res =
        battle_then [ black_m ~shade []; black_m ~shade loss_line; black_m [] ]
      in
      assert_that res
        (is_error_and_holds (contains_substring "the battle was lost")))
    [
      Fun.id;
      (fun c -> c *. 0.9);
      (fun c -> c *. 1.1);
      (fun c -> c +. 12.);
      (fun c -> c +. (0.1 *. (128. -. c)));
    ]

(* A win's fade to a cutscene: black with no dialog box (3.2 s at the Poison
   base's gate), then the overworld: the battle is over. *)
let test_win_black_without_talk_is_over _ =
  assert_that (battle_then ~ms_each:3_200 [ black_m [] ]) (equal_to (Ok ()))

let titan_phase () =
  (Titan_battle.live_game_steps ~moves:Sv_rules.Action.default_move_slots
     ~picture ~log:ignore)
    .play_phase
    ~end_on_dialog:true ~double:false

(* A Titan phase to its talk: a move, then the talk prints (nothing pressed)
   and ends the phase once its arrow shows, the talk left for the next step. *)
let test_titan_phase_ends_at_talk _ =
  let state = ref `Battle_menu in
  let presses_during_talk = ref 0 in
  let printing_reads = ref 0 in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Turn
    (* The B after a move's A (a refusal's message closed). *)
    | `Turn, Some Wire.B -> state := `Printing
    | (`Printing | `Talk), Some _ -> incr presses_during_talk
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Turn -> blank_m
    | `Printing ->
        incr printing_reads;
        if !printing_reads > 3 then state := `Talk;
        talk_m ~arrow:false
    | `Talk -> talk_m ~arrow:true
  in
  let res = run_scripted ~on_submit ~current_frame titan_phase in
  assert_that res (equal_to (Ok ()));
  assert_that !presses_during_talk (equal_to ~printer:string_of_int 0)

(* The lead faints: "Use next Pokemon?" is answered Yes (A), the party list
   sends in slot 1, and the phase goes on to the talk. *)
let test_titan_faint_sends_in_next _ =
  let state = ref `Battle_menu in
  let party_cursor = ref 0 in
  let party_a = ref 0 in
  let sent_in = ref (-1) in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Use_next
    | `Use_next, Some Wire.A -> state := `Party_menu
    | `Party_menu, Some Wire.Down -> party_cursor := min 5 (!party_cursor + 1)
    | `Party_menu, Some Wire.A ->
        incr party_a;
        if !party_a >= 2 then (
          sent_in := !party_cursor;
          state := `Talk)
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Use_next -> use_next_m
    | `Party_menu -> party_menu_m !party_cursor
    | `Talk -> talk_m ~arrow:true
  in
  let res = run_scripted ~on_submit ~current_frame titan_phase in
  assert_that res (equal_to (Ok ()));
  assert_that !sent_in (equal_to ~printer:string_of_int 1)

(* Between two phases: A on each line of the talk until the battle menu is
   back. *)
let test_titan_talk_cleared_to_battle_menu _ =
  let lines = ref 3 in
  let on_submit cmds =
    match first_button cmds with
    | Some Wire.A when !lines > 0 -> decr lines
    | _ -> ()
  in
  let current_frame () =
    if !lines > 0 then talk_m ~arrow:true else battle_menu_m 0
  in
  let res =
    run_scripted ~on_submit ~current_frame
      (Titan_battle.live_game_steps ~moves:Sv_rules.Action.default_move_slots
         ~picture ~log:ignore)
        .resume_after_talk
  in
  assert_that res (equal_to (Ok ()));
  assert_that !lines (equal_to ~printer:string_of_int 0)

(* The evolution scene's backdrop, as Sv_readers.Evolution_scene reads it off
   the menus' probes: the party rows cyan and the action menu's first rows
   lavender before the evolution, then bright and peach after the flash. *)
let scene_m ~left ~right : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.init 6 (fun i -> (Printf.sprintf "sv.battle_party_menu.%d" i, left))
      @ List.init 2 (fun i -> (Printf.sprintf "sv.battle_menu.%d" i, right));
  }

let before_m =
  scene_m
    ~left:(stats (60., 250., 255.) 8.)
    ~right:(stats (200., 200., 240.) 8.)

let lit_m =
  scene_m
    ~left:(stats (210., 240., 160.) 8.)
    ~right:(stats (255., 190., 170.) 8.)

(* After the winning move: the battle's last line (B), then the evolution
   scene (before and after the flash), then the overworld. The scene is let
   run with A, never B (B would cancel it), and the battle ends in the
   overworld. *)
let test_evolution_after_battle_runs _ =
  let state = ref `Battle_menu in
  let ticks = ref 0 in
  let scene_presses = ref [] in
  let lines = ref [] in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Battle_menu, Some Wire.A -> state := `Move_menu
    | `Move_menu, Some Wire.A -> state := `Turn
    (* The B after a move's A, then the first B on the battle's last line. *)
    | `Turn, Some Wire.B -> state := `Last_line
    | `Last_line, Some Wire.B -> state := `Scene
    | `Scene, b ->
        Option.iter
          (fun b -> scene_presses := Wire.string_of_button b :: !scene_presses)
          b;
        incr ticks
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Battle_menu -> battle_menu_m 0
    | `Move_menu -> move_menu_m 0
    | `Turn | `Last_line -> blank_m
    | `Scene when !ticks < 5 -> before_m
    | `Scene when !ticks < 9 -> lit_m
    | `Scene -> overworld_m
  in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~picture ~log:(fun l -> lines := l :: !lines) ())
  in
  assert_that res (equal_to (Ok ()));
  assert_that
    (List.mem "B" !scene_presses)
    (equal_to ~printer:string_of_bool false);
  assert_that
    (List.mem "A" !scene_presses)
    (equal_to ~printer:string_of_bool true);
  assert_that
    (String.concat "\n" (List.rev !lines))
    (contains_substring "Level up: slot 1: evolving, let it run.")

let () =
  run_test_tt_main
    ("Sv_actions.Trainer_battle"
    >::: [
           "a wild battle is fought, then fails"
           >:: test_wild_battle_fought_then_fails;
           "no ball button: the trainer's battle"
           >:: test_no_ball_button_is_the_trainers;
           "disabled move backing out to action menu rotates to slot 2"
           >:: test_disabled_move_backs_out_and_rotates;
           "a plan's moves are tried in its order" >:: test_plan_moves_in_order;
           "forced switch-in selects party slot 1" >:: test_forced_switch_in;
           "heals from Bag when active HP is low" >:: test_heals_when_hp_low;
           "ignores overworld false positive before first menu"
           >:: test_ignores_overworld_before_first_menu;
           "backs out of an open move list"
           >:: test_backs_out_of_an_open_move_list;
           "backs out of empty Bag and attacks"
           >:: test_heal_unavailable_falls_through;
           "terastallizes once on turn 1 and not turn 2"
           >:: test_terastallizes_once_on_turn_1;
           "step_cursor survives a single None frame on move menu"
           >:: test_move_cursor_survives_single_none_frame;
           "switch_in debounce ignores single-frame party menu flash"
           >:: test_switch_in_debounce_ignores_single_frame_flash;
           "post-battle presses A after 65 s to clear A-only victory card"
           >:: test_post_battle_presses_a_after_65s;
           "a Titan phase ends at its talk, pressing nothing on it"
           >:: test_titan_phase_ends_at_talk;
           "a Titan battle's faint: Use next Yes, then slot 1 sent in"
           >:: test_titan_faint_sends_in_next;
           "a Titan's talk between phases: A until the battle menu"
           >:: test_titan_talk_cleared_to_battle_menu;
           "an evolution after the battle runs with A, never B"
           >:: test_evolution_after_battle_runs;
           "a loss (a talk on a black screen) fails the battle"
           >:: test_loss_fails_the_battle;
           "a win's black fade without a talk ends the battle"
           >:: test_win_black_without_talk_is_over;
         ])
