open Fake_battle

let luxury = Throw "Luxury Ball"
let dusk = Throw "Dusk Ball"

(* Console A run 2026-11-27-01-battle-catch-testing-4 used slot 1
   for sleep, setup, False Swipe, and recovery. Groudon can use Rest
   after a breakout, forcing another False Swipe. *)
let groudon_turns =
  [
    (Move (1, 3), [ Sleep ]);
    (Move (1, 4), []);
    (Move (1, 4), []);
    (Move (1, 4), []);
    (Move (1, 2), [ Foe_hp 1 ]);
    (luxury, [ Player_hp 4; Wake ]);
    (Move (1, 1), [ Player_hp 10 ]);
    (Move (1, 3), [ Sleep ]);
    (luxury, [ Wake; Rest ]);
    (Move (1, 2), [ Foe_hp 1 ]);
    (luxury, []);
    (luxury, [ Player_hp 4; Wake ]);
    (Move (1, 1), [ Player_hp 10 ]);
    (Move (1, 3), [ Sleep ]);
    (luxury, [ Wake; Rest ]);
    (Move (1, 2), [ Foe_hp 1 ]);
    (luxury, []);
    (luxury, []);
    (luxury, []);
    (luxury, [ Player_hp 4 ]);
    (Move (1, 1), [ Player_hp 10 ]);
    (luxury, []);
    (luxury, []);
    (luxury, [ Caught ]);
  ]

(* Kyogre with Venusaur (2) putting it to sleep and False Swiping, Milotic
   (3) walling while Aqua Ring ticks. Milotic faints once, so Venusaur comes
   back in and heals with medicine. *)
let kyogre_turns =
  [
    (Move (2, 1), [ Sleep ]);
    (Move (2, 2), [ Foe_hp 1 ]);
    (Change 3, []);
    (luxury, [ Player_hp 4 ]);
    (Move (3, 4), [ Player_hp 10 ]);
    (luxury, [ Wake; Aqua_ring ]);
    (Change 2, []);
    (Move (2, 1), [ Sleep ]);
    (Change 3, []);
    (luxury, [ Wake; Faint ]);
    (Send_in 2, []);
    (Move (2, 1), [ Sleep; Player_hp 4 ]);
    (Medicine (2, "Potion"), [ Player_hp 10 ]);
    (Move (2, 2), [ Foe_hp 1 ]);
    (luxury, [ Caught ]);
  ]

(* Synthetic coverage for the optional heavy chipper and ball fallback. *)
let coverage_turns =
  [
    (Move (1, 1), [ Sleep ]);
    (Move (1, 4), []);
    (Move (1, 4), []);
    (Change 2, []);
    (Move (2, 1), [ Foe_hp 96 ]);
    (Move (2, 1), [ Foe_hp 48 ]);
    (Change 5, []);
    (Move (5, 2), [ Foe_hp 1 ]);
    (Change 3, []);
    (luxury, [ Player_hp 4 ]);
    (Move (3, 4), [ Player_hp 9 ]);
    (luxury, [ Wake ]);
    (Change 1, []);
    (Move (1, 1), [ Sleep ]);
    (luxury, [ Foe_hp 128 ]);
    (Change 5, []);
    (Move (5, 2), [ Foe_hp 1 ]);
    (Change 3, []);
    (luxury, [ Player_hp 4 ]);
    (Move (3, 4), [ Player_hp 10 ]);
    (dusk, []);
    (dusk, []);
    (dusk, []);
    (dusk, [ Caught ]);
  ]

(* Venusaur (1) with Stun Spore as move 3 and False Swipe as move 2, walling
   too. The foe is never asleep: the first Stun Spore misses (or meets
   Limber), the second lands, and from then on the PAR pill keeps the status
   move away. One False Swipe turn does nothing (our Pokémon fully paralysed,
   say by the foe's Static), so False Swipe simply comes again. *)
let paralysis_turns =
  [
    (Move (1, 3), []);
    (Move (1, 3), [ Paralyze ]);
    (Move (1, 2), []);
    (Move (1, 2), [ Foe_hp 1 ]);
    (luxury, [ Player_hp 6 ]);
    (luxury, []);
    (luxury, [ Caught ]);
  ]

(* A paralysed foe uses Rest: sleep replaces paralysis and its HP is full.
   Asleep counts as statused, so False Swipe comes without another Stun
   Spore; once it wakes healthy, Stun Spore comes again. *)
let paralysis_rest_turns =
  [
    (Move (1, 3), [ Paralyze ]);
    (Move (1, 2), [ Foe_hp 1 ]);
    (luxury, [ Rest ]);
    (Move (1, 2), [ Foe_hp 1 ]);
    (luxury, [ Wake ]);
    (Move (1, 3), [ Paralyze ]);
    (luxury, [ Caught ]);
  ]

let paralysis_options =
  [
    ("status_slot", "1");
    ("status_move", "3");
    ("false_swipe_slot", "1");
    ("false_swipe_move", "2");
    ("wall_slot", "1");
  ]

(* Console A's party (2026-11-29): Electrode (1) leads with Discharge,
   Thunder Wave, Gyro Ball, Mirror Coat; Venusaur (2) holds False Swipe as
   move 2, the setup move as move 4 and its heal as move 1. Electrode
   paralyses (the first Thunder Wave misses), Venusaur comes in to set up,
   heals once, False Swipes and throws. When the PAR pill goes (the foe's
   Shed Skin, say), Electrode comes back to paralyse again and throws from
   there. Discharge (Electrode's move 1) is never in the script, so the fake
   fails the test if the catcher ever picks it. *)
let electrode_lead_turns =
  [
    (Move (1, 2), []);
    (Move (1, 2), [ Paralyze ]);
    (Change 2, []);
    (Move (2, 4), []);
    (Move (2, 4), [ Player_hp 5 ]);
    (Move (2, 1), [ Player_hp 10 ]);
    (Move (2, 2), [ Foe_hp 1 ]);
    (luxury, []);
    (luxury, [ Cure ]);
    (Change 1, []);
    (Move (1, 2), [ Paralyze ]);
    (luxury, []);
    (luxury, [ Caught ]);
  ]

let electrode_lead_options =
  [
    ("lead_slot", "1");
    ("status_slot", "1");
    ("status_move", "2");
    ("false_swipe_slot", "2");
    ("false_swipe_move", "2");
    ("setup_slot", "2");
    ("setup_move", "4");
    ("wall_slot", "2");
    ("wall_heal_move", "1");
  ]

(* Console A, 2026-11-29 (battle-catch-testing-5): the menu came up while
   the HP plates still slid in, and the catcher read that first frame: the
   sky behind Latios's bar as three tenths of HP with Latios at 1 HP, so
   Venusaur False Swiped turn after turn under Zen Headbutts until it fainted.
   Here the plates slide for 150 ms (reading three tenths for the foe, one
   for our Pokémon) on every menu: the catcher waits for the bars to settle,
   so it throws after Venusaur's setup and one False Swipe, and never heals
   at full HP. *)
let settle_turns =
  [
    (Move (1, 2), [ Paralyze ]);
    (Change 2, []);
    (Move (2, 4), []);
    (Move (2, 4), []);
    (Move (2, 2), [ Foe_hp 1 ]);
    (luxury, []);
    (luxury, [ Caught ]);
  ]

(* The same party when Venusaur, wall and False Swiper, faints with
   Latios paralysed and in the red (30 of 160 HP, above the 15% target):
   Electrode comes in and throws rather than pausing. *)
let swiper_fainted_turns =
  [
    (Move (1, 2), [ Paralyze ]);
    (Change 2, []);
    (Move (2, 4), []);
    (Move (2, 4), []);
    (Move (2, 2), [ Foe_hp 30; Faint ]);
    (Send_in 1, []);
    (luxury, []);
    (luxury, [ Caught ]);
  ]

(* Console A, 2026-11-29 (battle-catch-testing-6): the caught text, then the
   party's EXP panel, which waits for a button. The panel is not the catch:
   the catcher presses B through it, sees the caught Pokémon's screen,
   answers its nickname prompt No (B) and ends when the black screen is
   over. *)
let exp_panel_turns = [ (luxury, []); (luxury, [ Caught ]) ]

(* Console A, 2026-11-29 (battle-catch-testing-9): Latios fainted, the EXP
   panel came up, and the battle went black. Here it faints after a ball
   (Memento): the EXP panel and the black screen come as after a catch, but
   no caught screen, so it is not a catch. *)
let memento_turns = [ (luxury, []); (luxury, [ Foe_faints ]) ]

(* That run's options: balls only, no status, False Swipe, setup or wall. *)
let ball_only_options =
  [
    ("status_slot", "0");
    ("false_swipe_slot", "0");
    ("setup_slot", "0");
    ("wall_slot", "0");
  ]

(* Console A, 2026-11-29: Latias's Reflect Type made it Electric, so
   Electrode's Thunder Wave had no effect ("It doesn't affect Latias") and the
   catcher used it for 15 turns. Two turns in a row leaving the foe without a
   status give Thunder Wave up; Venusaur (2) puts Latias to sleep with Sleep
   Powder (move 3), False Swipes and throws. *)
let reflect_type_turns =
  [
    (Move (1, 2), []);
    (Move (1, 2), []);
    (Change 2, []);
    (Move (2, 3), [ Sleep ]);
    (Move (2, 2), [ Foe_hp 1 ]);
    (luxury, [ Caught ]);
  ]

let reflect_type_options =
  [
    ("lead_slot", "1");
    ("status_slot", "1");
    ("status_move", "2");
    ("fallback_status_slot", "2");
    ("fallback_status_move", "3");
    ("false_swipe_slot", "2");
    ("false_swipe_move", "2");
    ("wall_slot", "2");
    ("wall_heal_move", "1");
  ]

(* The same foe with no fallback status user: the catcher pauses after two
   Thunder Waves instead of using a third. *)
let immune_turns = [ (Move (1, 2), []); (Move (1, 2), []) ]

(* Console A, 2026-11-29 (battle-catch-testing-9): the catcher was started
   again after Venusaur (2) had come in for Electrode (1) and Swampert (6)
   for Venusaur, so the list read Swampert, Electrode, Milotic, Infernape,
   Garchomp, Venusaur. Told that order, the catcher finds Venusaur on row 5
   for its setup and False Swipe; Latios is paralysed at full HP. *)
let restart_rows = [ 6; 1; 3; 4; 5; 2 ]

let restart_turns =
  [
    (Change 2, []);
    (Move (2, 4), []);
    (Move (2, 4), []);
    (Move (2, 2), [ Foe_hp 1 ]);
    (luxury, [ Caught ]);
  ]

let restart_options = ("battle_rows", "6,1,3,4,5,2") :: electrode_lead_options

(* Latios paralysed at 1 HP with Venusaur out: only balls and heals. At 4
   tenths HP Venusaur takes the Full Restore (row 5), then a Max Potion (row
   4), never Synthesis while one is left. *)
let medicine_turns =
  [
    (luxury, [ Player_hp 4 ]);
    (Medicine (2, "Full Restore"), [ Player_hp 10 ]);
    (luxury, [ Player_hp 3 ]);
    (Medicine (2, "Max Potion"), [ Player_hp 10 ]);
    (luxury, [ Caught ]);
  ]

let venusaur_out_options =
  ("battle_rows", "2,1,3,4,5,6") :: electrode_lead_options

let medicine_options =
  ("full_restores", "1") :: ("max_potions", "2") :: venusaur_out_options

(* Venusaur faints with Latios paralysed at 1 HP: Electrode comes in from
   row 1 and throws; Discharge is never in the script. *)
let throw_faint_turns =
  [ (luxury, [ Faint ]); (Send_in 1, []); (luxury, [ Caught ]) ]

(* The user, 2026-11-30: a shiny Latios took 35 turns, 18 balls and 11
   heals. With the default heal_reserve (2) and six Pokémon standing,
   Venusaur (2: wall and False Swiper) at 4 tenths HP throws instead of
   taking the Full Restore and faints; Electrode, next in the send-in order,
   comes in and throws. *)
let held_heal_turns =
  [
    (luxury, [ Player_hp 4 ]);
    (luxury, [ Faint ]);
    (Send_in 1, []);
    (luxury, [ Caught ]);
  ]

let held_heal_options = ("heal_reserve", "2") :: medicine_options

(* With only Venusaur and Electrode left (2 = heal_reserve), the heals come
   as before. *)
let reserve_heal_options = ("fainted_slots", "3,4,5,6") :: held_heal_options

(* Console A, 2026-11-29 (battle-catch-testing-13): Venusaur's Synthesis
   (move 1) at 0/5 from earlier battles, where A does nothing; the catcher
   chose it and sat on the move list until it timed out. Here the list shows
   it red: the catcher backs out and heals Venusaur from the Bag instead
   (heal_row 0, a Potion), then throws. A shiny's catch would have stopped
   the same way. *)
let zero_pp_turns =
  [
    (luxury, [ Player_hp 4 ]);
    (Medicine (2, "Potion"), [ Player_hp 10 ]);
    (luxury, [ Caught ]);
  ]

let text_keys =
  [ "target"; "ball"; "fallback_ball"; "battle_rows"; "fainted_slots" ]

(* These scripts heal whenever HP runs low, as the catcher did before
   [heal_reserve]: 6 never holds a heal back. A script for the held heals
   passes its own. *)
let options ?(heal_reserve = "6") ~target pairs =
  let declare (key, _) : Run_options.declared =
    let value =
      if List.mem key text_keys then Run_options.Text
      else Run_options.Int_range (-20, 99)
    in
    { key; value; presence = Required; doc = key }
  in
  let pairs =
    if List.mem_assoc "heal_reserve" pairs then ("target", target) :: pairs
    else ("target", target) :: ("heal_reserve", heal_reserve) :: pairs
  in
  Result.get_ok (Run_options.check (List.map declare pairs) pairs)

let run state options =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  play state
    (Bdsp_battle_catch.Battle_catch.run ~picture
       ~medicine_icons:Fake_bag.icon_pngs ~ball_icons:Fake_carousel.icon_pngs
       ~options)

let check_catch ?lead ?rows ?foe_hp ?paralyzed ?no_pp ?(hud_slide_ms = 0.)
    ?(ends = Overworld) ~target ~row ~turns ~expected pairs =
  let state = open_battle ?lead ?rows ?foe_hp ?paralyzed ?no_pp ~row turns in
  state.hud_slide_ms <- hud_slide_ms;
  let caught, result = run state (options ~target pairs) in
  if (not caught) || result <> expected then failwith result;
  if state.turns <> [] then failwith "catch reported before all turns played";
  if not state.nickname_declined then failwith "nickname prompt not declined";
  if state.screen <> ends then failwith "catch reported on another screen"

let check_memento () =
  let state = open_battle ~row:0 memento_turns in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let outcome =
    play state
      (Bdsp_battle_catch.Battle_catch.run_outcome ~picture
         ~medicine_icons:Fake_bag.icon_pngs ~ball_icons:Fake_carousel.icon_pngs
         ~options:(options ~target:"latios" ball_only_options))
  in
  (match outcome with
  | Ok (Pokemon_catch.Catch_runner.Foe_fainted _, line) ->
      if
        line
        <> "bdsp.battle_catch: FOE FAINTED, latios not caught (turns=2 balls=2)"
      then failwith line
  | Ok (_, line) | Error line -> failwith ("memento: not foe_fainted: " ^ line));
  if state.screen <> Overworld then failwith "memento: ended before the black"

let () =
  check_catch ~target:"groudon" ~row:1 ~turns:groudon_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT groudon (turns=24 balls=12 switches=0 heals=3)"
    [
      ("setup_slot", "1");
      ("setup_uses", "3");
      ("wall_slot", "1");
      ("wall_heal_move", "1");
    ];
  check_catch ~target:"kyogre" ~lead:2 ~row:2 ~turns:kyogre_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT kyogre (turns=14 balls=4 switches=4 heals=2)"
    [
      ("lead_slot", "2");
      ("status_slot", "2");
      ("status_move", "1");
      ("false_swipe_slot", "2");
      ("false_swipe_move", "2");
      ("wall_slot", "3");
      ("wall_heal_move", "4");
    ];
  check_catch ~target:"generic" ~row:1 ~turns:coverage_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT generic (turns=24 balls=8 switches=6 heals=2)"
    [
      ("status_move", "1");
      ("wall_slot", "3");
      ("setup_slot", "1");
      ("chipper_slot", "2");
      ("false_swipe_slot", "5");
      ("wall_heal_move", "4");
      (* Two Lefts from the Luxury Ball reach the Nest Ball: the carousel is
         read on three more to the Dusk Ball. *)
      ("fallback_ball", "dusk");
      ("fallback_ball_steps", "-2");
      ("fallback_turn", "20");
    ];
  check_catch ~target:"groudon" ~row:0 ~turns:paralysis_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT groudon (turns=7 balls=3 switches=0 heals=0)"
    paralysis_options;
  check_catch ~target:"groudon" ~row:0 ~turns:paralysis_rest_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT groudon (turns=7 balls=3 switches=0 heals=0)"
    paralysis_options;
  check_catch ~target:"latios" ~row:0 ~turns:electrode_lead_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=13 balls=4 switches=2 heals=1)"
    electrode_lead_options;
  check_catch ~target:"latias" ~row:0 ~turns:reflect_type_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latias (turns=6 balls=1 switches=1 heals=0)"
    reflect_type_options;
  check_catch ~target:"latios" ~row:0 ~hud_slide_ms:150. ~turns:settle_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=7 balls=2 switches=1 heals=0)"
    electrode_lead_options;
  check_catch ~target:"latios" ~row:0 ~turns:swiper_fainted_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=7 balls=2 switches=2 heals=0)"
    electrode_lead_options;
  check_catch ~target:"latios" ~rows:restart_rows ~paralyzed:true ~row:0
    ~turns:restart_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=5 balls=1 switches=1 heals=0)"
    restart_options;
  (* Without the list's order the catcher takes row 1 for Venusaur and sends
     in Electrode: the regression. *)
  (match
     run
       (open_battle ~rows:restart_rows ~paralyzed:true ~row:0 restart_turns)
       (options ~target:"latios" electrode_lead_options)
   with
  | _ -> failwith "save order was taken for the list's rows"
  | exception Failure msg ->
      if msg <> "expected switch to slot 2, got switch to slot 1" then
        failwith msg);
  check_catch ~target:"latios" ~rows:[ 2; 1; 3; 4; 5; 6 ] ~foe_hp:1
    ~paralyzed:true ~row:0 ~turns:medicine_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=5 balls=3 switches=0 heals=2)"
    medicine_options;
  check_catch ~target:"latios" ~rows:[ 2; 1; 3; 4; 5; 6 ] ~foe_hp:1
    ~paralyzed:true ~row:0 ~turns:held_heal_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=3 balls=3 switches=1 heals=0)"
    held_heal_options;
  check_catch ~target:"latios" ~rows:[ 2; 1; 3; 4; 5; 6 ] ~foe_hp:1
    ~paralyzed:true ~row:0 ~turns:medicine_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=5 balls=3 switches=0 heals=2)"
    reserve_heal_options;
  check_catch ~target:"latios" ~rows:[ 2; 1; 3; 4; 5; 6 ] ~foe_hp:1
    ~paralyzed:true ~row:0 ~turns:throw_faint_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=2 balls=2 switches=1 heals=0)"
    venusaur_out_options;
  check_catch ~target:"latios" ~rows:[ 2; 1; 3; 4; 5; 6 ] ~foe_hp:1
    ~paralyzed:true
    ~no_pp:[ (2, 1) ]
    ~row:0 ~turns:zero_pp_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=3 balls=2 switches=0 heals=1)"
    venusaur_out_options;
  check_catch ~target:"latios" ~row:0 ~turns:exp_panel_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT latios (turns=2 balls=2 switches=0 heals=0)"
    ball_only_options;
  check_memento ();
  let immune_options =
    List.filter
      (fun (key, _) ->
        not (List.mem key [ "fallback_status_slot"; "fallback_status_move" ]))
      reflect_type_options
  in
  let state = open_battle ~row:0 immune_turns in
  let caught, result = run state (options ~target:"latias" immune_options) in
  if
    caught
    || result
       <> "bdsp.battle_catch: paused on latias (status move has no effect on \
           the foe after 2 tries in a row; turns=2 balls=0)"
  then failwith result;
  if state.turns <> [] then failwith "paused before both Thunder Waves";
  (* ball=master: no Master Ball template, so the throw pauses before X. *)
  let state =
    open_battle ~rows:[ 2; 1; 3; 4; 5; 6 ] ~foe_hp:1 ~paralyzed:true ~row:0 []
  in
  let caught, result =
    run state
      (options ~target:"latios" (("ball", "master") :: venusaur_out_options))
  in
  if
    caught
    || result
       <> "bdsp.battle_catch: failed on latios (BDSP: no icon template for \
           Master Ball, so the ball carousel cannot be checked for it; nothing \
           thrown; turns=0)"
  then failwith result;
  if state.screen <> Battle 0 then failwith "X pressed for a Master Ball";
  (* A Bag without the Luxury Ball: a lap of the carousel, nothing thrown. *)
  let carousel =
    Fake_carousel.make
      (List.filter (( <> ) "Luxury Ball") Fake_carousel.console_a)
  in
  let state =
    open_battle ~rows:[ 2; 1; 3; 4; 5; 6 ] ~foe_hp:1 ~paralyzed:true ~carousel
      ~row:0 []
  in
  let caught, result =
    run state (options ~target:"latios" venusaur_out_options)
  in
  if
    caught
    || result
       <> "bdsp.battle_catch: failed on latios (BDSP: no Luxury Ball in the \
           ball carousel after a full lap (9 presses); nothing thrown; \
           turns=0)"
  then failwith result;
  if state.screen <> Balls then failwith "the carousel was left";
  let state = open_battle ~row:(-1) [] in
  let caught, result = run state (options ~target:"groudon" []) in
  if
    caught
    || result
       <> "bdsp.battle_catch: failed on groudon (timed out waiting for the \
           BDSP battle menu cursor; turns=0)"
  then failwith result;
  if state.screen <> Battle (-1) then
    failwith "the catcher sent input before reading the highlighted command"
