(* Octopus_battle and its tactics, against scripted battles whose menus answer
   the presses. *)

open OUnit2
open Matchers
module Battle = Octopath0_money_farm.Octopus_battle
module Reset_rule = Octopath0_money_farm.Reset_rule
module Place = Octopath0_readers.Party_place
open Scripted_battle

type reason = Reset_rule.reason =
  | Collector_down
  | No_money
  | Too_many_down of int
  | Lost of string
[@@deriving show { with_path = false }]

type ending = Battle.ending = Paid | Given_up of reason
[@@deriving show { with_path = false }]

type battle = Battle.t = { ending : ending; fallen : int } [@@deriving show]

let front row : Place.t = { row; side = Front }
let back row : Place.t = { row; side = Back }

let turn ?(opens_on = Octopath0_readers.Battle_cursor.Commands 0) ?(fallen = [])
    ?(max_boost = true) ?row actor =
  let row = Option.value ~default:(party actor).home.row row in
  Turn { actor; row; opens_on; fallen; max_boost }

let first_turn =
  [ turn Decoy; turn Netter; turn Healer; turn Collector; Playing [] ]

let skill ?on who list row ~boost = Uses { who; list; row; boost; on }
let netted = skill Netter Own 3 ~boost:0
let taunted = skill Decoy Own 3 ~boost:0

let first_moves =
  [
    taunted;
    netted;
    skill Healer Learned 0 ~boost:3 ~on:(front 3);
    skill Collector Learned 1 ~boost:3;
  ]

let paid = first_turn @ [ Message Money_received; Playing [] ]
let thief_out = [ Message Escaped; Nothing ]

let full_round =
  paid @ [ turn Netter; turn Healer; turn Decoy; Playing [] ] @ thief_out

let spark_before_payout =
  first_turn
  @ [ Spark; Playing []; Message Money_received; Playing []; turn Decoy ]
  @ thief_out

let failed_escape =
  paid
  @ [ turn Decoy; Message Escape_failed; Playing [ front 0 ] ]
  @ [
      turn Netter ~opens_on:(Skills 3);
      turn Reviver ~row:0 ~fallen:[ back 0 ];
      turn Thief ~opens_on:(Commands 6) ~fallen:[ back 0 ];
      Playing [ back 0 ];
    ]
  @ thief_out

let thief_down =
  paid
  @ [ turn Decoy ~opens_on:(Commands 6) ~fallen:[ back 2 ]; Playing [] ]
  @ thief_out

let row_3_down =
  paid @ [ turn Healer ~fallen:[ front 2; back 2 ]; Playing [] ] @ thief_out

let short_of_bp =
  [
    turn Collector ~max_boost:false;
    turn Collector;
    Message Money_received;
    turn Thief;
    Message Escaped;
  ]

let four = [ front 0; back 0; front 1; back 2 ]

(* The battle makes these moves, in order, and ends so. *)
let plays beats moves ending ~fallen _ =
  let steps, made = steps beats in
  let result = Battle.fight ~party steps in
  assert_that (made ())
    (equal_to ~printer:[%show: Scripted_battle.move list] moves);
  assert_that result
    (is_ok_and_holds (equal_to ~printer:show_battle { ending; fallen }))

let test_no_turn _ =
  let steps, _ = steps [ Nothing ] in
  assert_that
    (Battle.fight ~party steps)
    (is_error_and_holds
       (equal_to ~printer:Fun.id "no turn opens in the battle"))

let tests =
  [
    "a spark before the payout is no turn"
    >:: plays spark_before_payout
          (first_moves @ [ Escapes Thief ])
          Paid ~fallen:0;
    "takes the money and brings the thief in to escape"
    >:: plays full_round
          (first_moves @ [ netted; Defends Healer; Escapes Thief ])
          Paid ~fallen:0;
    "tries again after a failed escape, the thief already in front"
    >:: plays failed_escape
          (first_moves
          @ [ Escapes Thief; netted; Defends Reviver; Escapes Thief ])
          Paid ~fallen:1;
    "the front member of row 3 escapes when the thief is down"
    >:: plays thief_down (first_moves @ [ Escapes Decoy ]) Paid ~fallen:1;
    "anyone escapes when row 3 is down"
    >:: plays row_3_down (first_moves @ [ Escapes Healer ]) Paid ~fallen:2;
    "resets when the money taker is down before moving"
    >:: plays
          [ turn Decoy; turn Netter ~fallen:[ back 3 ] ]
          [ taunted ] (Given_up Collector_down) ~fallen:1;
    "resets when the money skill pays nothing"
    >:: plays
          (first_turn @ [ turn Decoy ])
          first_moves (Given_up No_money) ~fallen:0;
    "resets once four are down, without waiting for a turn"
    >:: plays
          (paid @ [ Playing four; Playing four ])
          first_moves (Given_up (Too_many_down 4)) ~fallen:4;
    "keeps the money skill for a turn with BP for MAX"
    >:: plays short_of_bp
          [
            Defends Collector; skill Collector Learned 1 ~boost:3; Escapes Thief;
          ]
          Paid ~fallen:0;
    "stops when no turn ever opens" >:: test_no_turn;
  ]

let () = run_test_tt_main ("octopus_battle" >::: tests)
