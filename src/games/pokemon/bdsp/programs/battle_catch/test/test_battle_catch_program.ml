open Fake_battle

let luxury = Throw "Luxury Ball"
let timer = Throw "Timer Ball"

(* Groudon hits the wall twice, wakes up, and heals out of red HP after a
   breakout. The catcher goes back to Sleep Powder and False Swipe, then
   falls back from Luxury to Timer Balls on turn 21. *)
let groudon_turns =
  [
    (Move (1, 1), [ Sleep ]);
    (Move (1, 4), []);
    (Move (1, 4), []);
    (Change 2, []);
    (Move (2, 1), [ Foe_hp 6 ]);
    (Move (2, 1), [ Foe_hp 3 ]);
    (Change 5, []);
    (Move (5, 2), [ Foe_hp 1 ]);
    (Change 3, []);
    (luxury, [ Player_hp 4 ]);
    (Move (3, 4), [ Player_hp 9 ]);
    (luxury, [ Wake ]);
    (Change 1, []);
    (Move (1, 1), [ Sleep ]);
    (luxury, [ Foe_hp 8 ]);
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

(* Kyogre uses Rest, then knocks out the wall. The forced switch should
   select a live party member and the catcher should use Bag heals for
   both the wall before it faints and the False Swipe user afterward. *)
let kyogre_turns =
  [
    (Move (1, 1), [ Sleep ]);
    (Change 2, []);
    (Move (2, 2), [ Foe_hp 1 ]);
    (Change 3, []);
    (luxury, [ Player_hp 4 ]);
    (Medicine 3, [ Player_hp 10 ]);
    (luxury, [ Foe_hp 8; Sleep ]);
    (Change 2, []);
    (Move (2, 2), [ Foe_hp 1 ]);
    (Change 3, []);
    (luxury, [ Faint ]);
    (Send_in 1, []);
    (luxury, [ Wake ]);
    (Move (1, 1), [ Sleep ]);
    (luxury, [ Foe_hp 8; Sleep ]);
    (Change 2, []);
    (Move (2, 2), [ Foe_hp 1 ]);
    (luxury, [ Player_hp 4 ]);
    (Medicine 2, [ Player_hp 10 ]);
    (luxury, []);
    (luxury, []);
    (luxury, []);
    (luxury, []);
    (luxury, []);
    (luxury, [ Caught ]);
  ]

let options ~target pairs =
  let declare (key, _) : Run_options.declared =
    let value =
      if List.mem key [ "target"; "fallback_ball" ] then Run_options.Text
      else Run_options.Int_range (-20, 99)
    in
    { key; value; presence = Required; doc = key }
  in
  let pairs =
    [ ("target", target); ("sleep_move", "1"); ("wall_slot", "3") ] @ pairs
  in
  Result.get_ok (Run_options.check (List.map declare pairs) pairs)

let run state options =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  play state (Bdsp_battle_catch.Battle_catch.run ~picture ~options)

let check_catch ~target ~row ~turns ~expected pairs =
  let state = open_battle ~row turns in
  let caught, result = run state (options ~target pairs) in
  if (not caught) || result <> expected then failwith result;
  if state.turns <> [] then failwith "catch reported before all turns played";
  if state.screen <> Overworld then
    failwith "catch reported before fade cleared"

let () =
  check_catch ~target:"groudon" ~row:1 ~turns:groudon_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT groudon (turns=24 balls=8 switches=6 heals=2)"
    [
      ("setup_slot", "1");
      ("chipper_slot", "2");
      ("false_swipe_slot", "5");
      ("wall_heal_move", "4");
      ("fallback_ball", "timer");
      ("fallback_ball_steps", "-2");
      ("fallback_turn", "20");
    ];
  check_catch ~target:"kyogre" ~row:2 ~turns:kyogre_turns
    ~expected:
      "bdsp.battle_catch: CAUGHT kyogre (turns=24 balls=12 switches=6 heals=2)"
    [ ("false_swipe_slot", "2") ];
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
