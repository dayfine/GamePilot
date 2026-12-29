(* Octopath0_money_farm: when the farm stops, what a round does and what it
   reports, against a scripted game. *)

open OUnit2
open Matchers
module Farm = Octopath0_money_farm.Money_farm
module Battle = Octopath0_money_farm.Octopus_battle
module Farm_counters = Octopath0_money_farm.Farm_counters
module Reset_rule = Octopath0_money_farm.Reset_rule

type reason = Reset_rule.reason =
  | Collector_down
  | No_money
  | Too_many_down of int
  | Lost of string
[@@deriving show { with_path = false }]

type progress = Farm.progress = {
  paid : int;
  resets : reason list;
  items_used : int;
  earned : int;
}
[@@deriving show]

type counter = Wire.Watch.counter = {
  label : string;
  value : string;
  until_ms : int option;
}
[@@deriving show]

type failure = Farm.failure = { why : string; so_far : progress }
[@@deriving show]

type step = Rests | Finds_battle | Fights | Returns | Resets
[@@deriving show { with_path = false }]

let start_money = 1000
let pay = 100
let full_sp = 900
let sp_a_round = 30
let healing_sp = 60

type script = {
  endings : Battle.ending list;  (** then every battle pays *)
  lost_after : int;  (** no battle is found after this many *)
  tired_after : int;  (** the party is not fit after this many *)
}

let script = { endings = []; lost_after = max_int; tired_after = max_int }

(* The scripted game; [did] has the last step first. *)
type game = {
  mutable money : int;
  mutable fought : int;
  mutable did : step list;
}

let note game step =
  game.did <- step :: game.did;
  Ok ()

let rest script game () =
  let fit =
    if game.fought >= script.tired_after then Error "the healer lacks SP"
    else Ok ()
  in
  let tired = Int.min 1 game.fought in
  Result.map
    (fun () : Octopath0_actions.Ship_healing.result ->
      {
        money = game.money;
        fallen = 0;
        sp_spent = healing_sp * tired;
        items_used = tired;
        sp_found = full_sp - (sp_a_round * tired);
        sp_left = full_sp;
        fit;
      })
    (note game Rests)

let fight script game () =
  let ending =
    Option.value ~default:Battle.Paid (List.nth_opt script.endings game.fought)
  in
  game.fought <- game.fought + 1;
  if ending = Paid then game.money <- game.money + pay;
  Result.map (fun () : Battle.t -> { ending; fallen = 2 }) (note game Fights)

let game_steps ?(log = ignore) ?(show = ignore) script =
  let game = { money = start_money; fought = 0; did = [] } in
  let find_battle () =
    if game.fought >= script.lost_after then Error "no battle found"
    else note game Finds_battle
  in
  let steps : Farm.game_steps =
    {
      rest = rest script game;
      find_battle;
      fight = fight script game;
      return_to_ship = (fun () -> note game Returns);
      reset = (fun () -> note game Resets);
      log;
      show = (fun _ progress -> show progress);
    }
  in
  (steps, fun () -> List.rev game.did)

let given_up reason = Battle.Given_up reason
let one_reset = { script with endings = [ given_up Reset_rule.No_money ] }

let resets_after_one_paid =
  let resets =
    List.init Farm.most_resets_in_a_row (fun _ -> given_up No_money)
  in
  { script with endings = Paid :: resets }

let meets_goal ?money script ~rounds progress _ =
  let steps, _ = game_steps script in
  assert_that
    (Farm.run steps { paid_rounds = rounds; money })
    (is_ok_and_holds (equal_to ~printer:show_progress progress))

let fails script ~rounds failure _ =
  let steps, _ = game_steps script in
  assert_that
    (Farm.run steps { paid_rounds = rounds; money = None })
    (is_error_and_holds (equal_to ~printer:show_failure failure))

(* One paid round, after which these steps were taken. *)
let takes ?(change = Fun.id) script expected _ =
  let steps, did = game_steps script in
  assert_that (Farm.run (change steps) { paid_rounds = 1; money = None }) is_ok;
  assert_that (did ()) (equal_to ~printer:[%show: step list] expected)

let after_a_reset =
  [
    Rests;
    Finds_battle;
    Fights;
    Resets;
    Rests;
    Finds_battle;
    Fights;
    Returns;
    Rests;
  ]

let first_return_fails (steps : Farm.game_steps) =
  let returns = ref 0 in
  let return_to_ship () =
    incr returns;
    if !returns = 1 then Error "no ship" else steps.return_to_ship ()
  in
  { steps with return_to_ship }

let test_unread_party _ =
  let steps, _ = game_steps script in
  assert_that
    (Farm.run
       { steps with rest = (fun () -> Error "no cards shown") }
       { paid_rounds = 3; money = None })
    (is_error_and_holds
       (equal_to ~printer:show_failure
          {
            why = "no cards shown";
            so_far = { paid = 0; resets = []; items_used = 0; earned = 0 };
          }))

let test_log _ =
  let lines = ref [] in
  let steps, _ = game_steps ~log:(fun s -> lines := s :: !lines) one_reset in
  assert_that (Farm.run steps { paid_rounds = 1; money = None }) is_ok;
  let line = equal_to ~printer:Fun.id in
  assert_that (List.rev !lines)
    (elements_are
       [
         line
           "Round 1: reset, taking the money failed; 2 down, 90 SP spent, 1 \
            items used; 0 of 1 rounds paid, 1 resets, 0 money earned.";
         line
           "Round 2: paid; 2 down, 90 SP spent, 1 items used; 1 of 1 rounds \
            paid, 1 resets, 100 money earned.";
       ])

let test_shows_each_round _ =
  let shown = ref [] in
  let show (p : progress) = shown := (p.paid, p.items_used) :: !shown in
  let steps, _ = game_steps ~show script in
  assert_that (Farm.run steps { paid_rounds = 2; money = None }) is_ok;
  assert_that (List.rev !shown)
    (equal_to ~printer:[%show: (int * int) list] [ (0, 0); (1, 1); (2, 2) ])

let shows ~minutes progress rows _ =
  let counter (label, value) = { label; value; until_ms = None } in
  assert_that
    (Farm_counters.rows ~minutes { paid_rounds = 75; money = None } progress)
    (equal_to ~printer:[%show: counter list] (List.map counter rows))

let counters =
  [
    "no pace and no reasons before the first round"
    >:: shows ~minutes:0.
          { paid = 0; resets = []; items_used = 1; earned = 0 }
          [
            ("Rounds paid", "0 of 75");
            ("Rounds played", "0");
            ("Resets", "0");
            ("Items used", "1");
            ("Money earned", "0");
          ];
    "resets are counted by reason"
    >:: shows ~minutes:10.
          {
            paid = 4;
            resets = [ No_money; Collector_down; No_money; Too_many_down 5 ];
            items_used = 6;
            earned = 200000;
          }
          [
            ("Rounds paid", "4 of 75");
            ("Rounds played", "8");
            ("Resets", "4");
            ("Resets: money taker fell first", "1");
            ("Resets: skill took no money", "2");
            ("Resets: too many fell", "1");
            ("Items used", "6");
            ("Money earned", "200000");
            ("Minutes per paid round", "2.5");
          ];
  ]

let resets_for collecting ~down reason _ =
  assert_that
    (Reset_rule.reason collecting ~down)
    (equal_to ~printer:[%show: reason option] reason)

let reset_rule =
  [
    "the money taker down before moving"
    >:: resets_for (Not_moved { down = true }) ~down:1 (Some Collector_down);
    "the money skill failed" >:: resets_for Failed ~down:0 (Some No_money);
    "three down, money taken" >:: resets_for Paid ~down:3 None;
    "four down, money taken"
    >:: resets_for Paid ~down:4 (Some (Too_many_down 4));
    "four down before the money"
    >:: resets_for (Not_moved { down = false }) ~down:4 (Some (Too_many_down 4));
    "nobody down" >:: resets_for (Not_moved { down = false }) ~down:0 None;
  ]

let two_paid = { paid = 2; resets = []; items_used = 2; earned = 200 }

let five_resets reason =
  {
    why = "5 resets in a row";
    so_far =
      {
        paid = 1;
        resets = List.init 5 (fun _ -> reason);
        items_used = 6;
        earned = 100;
      };
  }

let farm =
  [
    "stops after its paid rounds"
    >:: meets_goal script ~rounds:3
          { paid = 3; resets = []; items_used = 3; earned = 300 };
    "stops once the money is earned"
    >:: meets_goal ~money:150 script ~rounds:9 two_paid;
    "a reset round does not count toward the goal"
    >:: meets_goal one_reset ~rounds:2
          { two_paid with resets = [ No_money ]; items_used = 3 };
    "a round given up resets, rests and goes on"
    >:: takes
          { script with endings = [ given_up Collector_down ] }
          after_a_reset;
    "stops after several resets in a row"
    >:: fails resets_after_one_paid ~rounds:9 (five_resets No_money);
    "a party that is not fit fights no more"
    >:: fails
          { script with tired_after = 2 }
          ~rounds:9
          { why = "the healer lacks SP"; so_far = two_paid };
    "a party that is not fit after the last round still made it"
    >:: meets_goal { script with tired_after = 2 } ~rounds:2 two_paid;
    "a walk that fails resets, and stops it when it goes on failing"
    >:: fails
          { script with lost_after = 1 }
          ~rounds:5
          (five_resets (Lost "no battle found"));
    "a failed walk back resets, rests and goes on"
    >:: takes ~change:first_return_fails script after_a_reset;
    "a party it cannot read stops it before a battle" >:: test_unread_party;
    "logs a line for each round" >:: test_log;
    "shows its counters at the start and after each round"
    >:: test_shows_each_round;
  ]

let () =
  run_test_tt_main
    ("money_farm"
    >::: [
           "reset_rule" >::: reset_rule;
           "farm" >::: farm;
           "counters" >::: counters;
         ])
