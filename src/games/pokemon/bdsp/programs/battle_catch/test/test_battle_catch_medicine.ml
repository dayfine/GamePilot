(* The catcher's medicine heals on a fake Bag that remembers its cursor
   (Fake_bag), as console A's did on 2026-11-29 (battle-catch-testing-10):
   after the first Full Restore the Bag opened on Full Restore, and five Downs
   from there used a Paralyze Heal, then went on to a PP item. Here every heal
   reads the list onto the medicine, wherever the cursor starts and whether the
   list wraps or not, and pauses rather than use another item. *)

open OUnit2
open Fake_battle

let luxury = Throw "Luxury Ball"
let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* Venusaur (2) on the field, Latios paralysed at 1 HP: only balls and heals,
   as in test_battle_catch_program. *)
let base_options =
  [
    ("battle_rows", "2,1,3,4,5,6");
    ("lead_slot", "1");
    ("status_slot", "1");
    ("status_move", "2");
    ("false_swipe_slot", "2");
    ("false_swipe_move", "2");
    ("setup_slot", "2");
    ("setup_move", "4");
    ("wall_slot", "2");
    ("wall_heal_move", "1");
    (* Heal at every low HP, as these scripts need: 6 never holds one back. *)
    ("heal_reserve", "6");
  ]

let options pairs =
  let declare (key, _) : Run_options.declared =
    let value =
      if List.mem key [ "target"; "battle_rows" ] then Run_options.Text
      else Run_options.Int_range (-20, 99)
    in
    { key; value; presence = Required; doc = key }
  in
  let pairs = (("target", "latios") :: pairs) @ base_options in
  Result.get_ok (Run_options.check (List.map declare pairs) pairs)

let battle bag turns =
  open_battle ~rows:[ 2; 1; 3; 4; 5; 6 ] ~foe_hp:1 ~paralyzed:true ~bag ~row:0
    turns

let run state pairs =
  play state
    (Bdsp_battle_catch.Battle_catch.run ~picture
       ~medicine_icons:Fake_bag.icon_pngs ~ball_icons:Fake_carousel.icon_pngs
       ~options:(options pairs))

(* Console A's pocket with [restores] Full Restores. *)
let pocket restores =
  List.map
    (fun (name, n) ->
      if name = "Full Restore" then (name, restores) else (name, n))
    Fake_bag.console_a

let heal item = (Medicine (2, item), [ Player_hp 10 ])
let hurt = (luxury, [ Player_hp 4 ])

let assert_caught ~msg state pairs expected =
  let caught, result = run state pairs in
  assert_bool (msg ^ ": " ^ result) caught;
  assert_equal ~msg ~printer:Fun.id expected result;
  assert_bool (msg ^ ": turns left") (state.turns = [])

(* testing-10: three Full Restores in a row, the Bag opening on the last. *)
let test_remembered_cursor _ =
  let turns =
    [
      hurt;
      heal "Full Restore";
      hurt;
      heal "Full Restore";
      hurt;
      heal "Full Restore";
      (luxury, [ Caught ]);
    ]
  in
  let state = battle (Fake_bag.make (pocket 3)) turns in
  assert_caught ~msg:"three Full Restores" state
    [ ("full_restores", "3") ]
    "bdsp.battle_catch: CAUGHT latios (turns=7 balls=4 switches=0 heals=3)"

(* The cursor left on the last item (Ether) by an earlier battle. Looking
   Down first (the catcher takes the top for the start), a list that stops
   at its end turns back Up; one that wraps comes round from the top. *)
let from_bottom ~wraps _ =
  let bag = pocket 1 in
  let state =
    battle
      (Fake_bag.make ~wraps ~cursor:(List.length bag - 1) bag)
      [ hurt; heal "Full Restore"; (luxury, [ Caught ]) ]
  in
  assert_caught
    ~msg:(if wraps then "wrapping list" else "list stopping at its end")
    state
    [ ("full_restores", "1") ]
    "bdsp.battle_catch: CAUGHT latios (turns=3 balls=2 switches=0 heals=1)"

(* A Full Restore used up behind the catcher's back (the run said two, the Bag
   held one): the rows moved up, Max Potion stays, and the catch pauses on the
   second heal instead of using what sits on Full Restore's old row. *)
let test_used_up _ =
  let state =
    battle
      (Fake_bag.make (pocket 1))
      [ hurt; heal "Full Restore"; hurt; heal "Full Restore" ]
  in
  let caught, result =
    run state [ ("full_restores", "2"); ("max_potions", "2") ]
  in
  assert_bool "not caught" (not caught);
  assert_equal ~printer:Fun.id
    "bdsp.battle_catch: failed on latios (BDSP: no Full Restore on the \
     Medicine list after 90 presses both ways (used up, or not in the Medicine \
     pocket); nothing used; turns=3)"
    result;
  assert_equal ~msg:"the second Full Restore is still expected" 1
    (List.length state.turns)

let () =
  run_test_tt_main
    ("battle_catch medicine"
    >::: [
           "remembered cursor (testing-10)" >:: test_remembered_cursor;
           "from the bottom, no wrap" >:: from_bottom ~wraps:false;
           "from the bottom, wrapping" >:: from_bottom ~wraps:true;
           "a Full Restore used up" >:: test_used_up;
         ])
