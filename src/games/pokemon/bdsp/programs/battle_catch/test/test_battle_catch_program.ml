open Fake_battle

let luxury = Throw "Luxury Ball"
let timer = Throw "Timer Ball"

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

(* Use the documented Kyogre party layout from test_battle_catch_steps:
   Venusaur 2, Garchomp 5, Milotic 3. Aqua Ring keeps ticking through
   switches, sleep, and breakouts after Kyogre uses it. *)
let kyogre_turns =
  [
    (Move (2, 1), [ Sleep ]);
    (Change 5, []);
    (Move (5, 2), [ Foe_hp 1 ]);
    (Change 3, []);
    (luxury, [ Wake; Player_hp 4 ]);
    (Move (3, 4), [ Player_hp 9; Aqua_ring ]);
    (Change 2, []);
    (Move (2, 1), [ Sleep ]);
    (luxury, []);
    (luxury, []);
    (Change 5, []);
    (Move (5, 2), [ Foe_hp 1 ]);
    (Change 3, []);
    (luxury, [ Wake; Faint ]);
    (Send_in 2, []);
    (Move (2, 1), [ Sleep ]);
    (luxury, []);
    (Change 5, []);
    (Move (5, 2), [ Foe_hp 1 ]);
    (luxury, [ Wake; Player_hp 4 ]);
    (Medicine 5, [ Player_hp 10 ]);
    (Change 2, []);
    (Move (2, 1), [ Sleep ]);
    (Change 5, []);
    (Move (5, 2), [ Foe_hp 1 ]);
    (luxury, []);
    (luxury, []);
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
    (timer, []);
    (timer, []);
    (timer, []);
    (timer, [ Caught ]);
  ]

let options ~target pairs =
  let declare (key, _) : Run_options.declared =
    let value =
      if List.mem key [ "target"; "fallback_ball" ] then Run_options.Text
      else Run_options.Int_range (-20, 99)
    in
    { key; value; presence = Required; doc = key }
  in
  let pairs = ("target", target) :: pairs in
  Result.get_ok (Run_options.check (List.map declare pairs) pairs)

let run state options =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  play state (Bdsp_battle_catch.Battle_catch.run ~picture ~options)

let check_catch ?lead ~target ~row ~turns ~expected pairs =
  let state = open_battle ?lead ~row turns in
  let caught, result = run state (options ~target pairs) in
  if (not caught) || result <> expected then failwith result;
  if state.turns <> [] then failwith "catch reported before all turns played";
  if state.screen <> Overworld then
    failwith "catch reported before fade cleared"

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
      "bdsp.battle_catch: CAUGHT kyogre (turns=27 balls=9 switches=9 heals=2)"
    [
      ("lead_slot", "2");
      ("sleep_slot", "2");
      ("sleep_move", "1");
      ("false_swipe_slot", "5");
      ("wall_slot", "3");
      ("wall_heal_move", "4");
    ];
  check_catch ~target:"generic" ~row:1 ~turns:coverage_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT generic (turns=24 balls=8 switches=6 heals=2)"
    [
      ("sleep_move", "1");
      ("wall_slot", "3");
      ("setup_slot", "1");
      ("chipper_slot", "2");
      ("false_swipe_slot", "5");
      ("wall_heal_move", "4");
      ("fallback_ball", "timer");
      ("fallback_ball_steps", "-2");
      ("fallback_turn", "20");
    ];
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
