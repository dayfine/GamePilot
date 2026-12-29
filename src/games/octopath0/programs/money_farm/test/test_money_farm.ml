(* Octopath0_money_farm: when the farm stops, what a round does and what it
   reports, against a scripted game. *)

module Farm = Octopath0_money_farm.Money_farm
module Battle = Octopath0_money_farm.Octopus_battle
module Reset_rule = Octopath0_money_farm.Reset_rule

let case name input expectation = { Table_test.name; input; expectation }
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

type game = { mutable money : int; mutable fought : int; lines : Buffer.t }

let note game s =
  Buffer.add_string game.lines (s ^ " ");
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
    (note game "rest")

let fight script game () =
  let ending =
    Option.value ~default:Battle.Paid (List.nth_opt script.endings game.fought)
  in
  game.fought <- game.fought + 1;
  if ending = Paid then game.money <- game.money + pay;
  Result.map (fun () : Battle.t -> { ending; fallen = 2 }) (note game "fight")

let game_steps ?(log = ignore) script =
  let game = { money = start_money; fought = 0; lines = Buffer.create 64 } in
  let find_battle () =
    if game.fought >= script.lost_after then Error "no battle found"
    else note game "find"
  in
  let steps : Farm.game_steps =
    {
      rest = rest script game;
      find_battle;
      fight = fight script game;
      return_to_ship = (fun () -> note game "return");
      reset = (fun () -> note game "reset");
      log;
    }
  in
  (steps, fun () -> String.trim (Buffer.contents game.lines))

let progress_text (p : Farm.progress) =
  Printf.sprintf "%d paid, %d resets, %d earned" p.paid p.resets p.earned

let result_text = function
  | Ok p -> progress_text p
  | Error (f : Farm.failure) -> f.why ^ " after " ^ progress_text f.so_far

let farm ?money script paid_rounds () =
  let steps, _ = game_steps script in
  result_text (Farm.run steps { paid_rounds; money })

let steps_taken script paid_rounds () =
  let steps, trace = game_steps script in
  ignore (Farm.run steps { paid_rounds; money = None });
  trace ()

let logged script paid_rounds () =
  let lines = Buffer.create 256 in
  let log s = Buffer.add_string lines (s ^ "\n") in
  let steps, _ = game_steps ~log script in
  ignore (Farm.run steps { paid_rounds; money = None });
  String.trim (Buffer.contents lines)

let unread_party () =
  let steps, _ = game_steps script in
  let steps = { steps with rest = (fun () -> Error "no cards shown") } in
  result_text (Farm.run steps { paid_rounds = 3; money = None })

let failed_return () =
  let steps, trace = game_steps script in
  let returns = ref 0 in
  let return_to_ship () =
    incr returns;
    if !returns = 1 then Error "no ship" else steps.return_to_ship ()
  in
  ignore
    (Farm.run { steps with return_to_ship } { paid_rounds = 1; money = None });
  trace ()

let reset_text collecting down () =
  Option.fold ~none:"go on" ~some:Reset_rule.text
    (Reset_rule.reason collecting ~down)

let reset_rule_cases =
  [
    case "the money taker down before moving"
      (reset_text (Not_moved { down = true }) 1)
      "the money taker fell before moving";
    case "the money skill failed" (reset_text Failed 0)
      "taking the money failed";
    case "three down, money taken" (reset_text Paid 3) "go on";
    case "four down, money taken" (reset_text Paid 4) "4 members have fallen";
    case "four down before the money"
      (reset_text (Not_moved { down = false }) 4)
      "4 members have fallen";
    case "nobody down" (reset_text (Not_moved { down = false }) 0) "go on";
  ]

let given_up reason = Battle.Given_up reason
let one_reset = { script with endings = [ given_up No_money ] }

let () =
  Table_test.run "reset_rule" reset_rule_cases;
  Table_test.run "money_farm"
    [
      case "stops after its paid rounds" (farm script 3)
        "3 paid, 0 resets, 300 earned";
      case "stops once the money is earned" (farm ~money:150 script 9)
        "2 paid, 0 resets, 200 earned";
      case "a reset round does not count toward the goal" (farm one_reset 2)
        "2 paid, 1 resets, 200 earned";
      case "a round given up resets, rests and goes on"
        (steps_taken { script with endings = [ given_up Collector_down ] } 1)
        "rest find fight reset rest find fight return rest";
      case "stops after several resets in a row"
        (farm
           {
             script with
             endings =
               Paid
               :: List.init Farm.most_resets_in_a_row (fun _ ->
                      given_up No_money);
           }
           9)
        "5 resets in a row after 1 paid, 5 resets, 100 earned";
      case "a party that is not fit fights no more"
        (farm { script with tired_after = 2 } 9)
        "the healer lacks SP after 2 paid, 0 resets, 200 earned";
      case "a party that is not fit after the last round still made it"
        (farm { script with tired_after = 2 } 2)
        "2 paid, 0 resets, 200 earned";
      case "a walk that fails resets, and stops it when it goes on failing"
        (farm { script with lost_after = 1 } 5)
        "5 resets in a row after 1 paid, 5 resets, 100 earned";
      case "a failed walk back resets, rests and goes on" failed_return
        "rest find fight reset rest find fight return rest";
      case "a party it cannot read stops it before a battle" unread_party
        "no cards shown after 0 paid, 0 resets, 0 earned";
      case "logs a line for each round" (logged one_reset 1)
        "Round 1: reset, taking the money failed; 2 down, 90 SP spent, 1 items \
         used; 0 of 1 rounds paid, 1 resets, 0 money earned.\n\
         Round 2: paid; 2 down, 90 SP spent, 1 items used; 1 of 1 rounds paid, \
         1 resets, 100 money earned.";
    ]
