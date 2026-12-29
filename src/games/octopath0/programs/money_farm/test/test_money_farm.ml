(* Octopath0_money_farm: when the farm stops, when it rests and what it reports,
   against a scripted game. *)

module Farm = Octopath0_money_farm.Money_farm

let case name input expectation = { Table_test.name; input; expectation }
let start_money = 1000
let money_per_win = 100

(* A game whose battles end as [ends] says (then all won), whose party is tired
   before the battles numbered in [tired]. Returns the steps taken, too. *)
let fake_game_steps ?(ends = []) ?(tired = []) ?(lost_after = max_int) () =
  let money = ref start_money and fought = ref 0 and trace = Buffer.create 64 in
  let note s = Buffer.add_string trace (s ^ " ") in
  let fight () =
    let battle_end =
      Option.value ~default:Farm.Won (List.nth_opt ends !fought)
    in
    incr fought;
    if battle_end = Farm.Won then money := !money + money_per_win;
    note "fight";
    Ok battle_end
  in
  let find_battle () =
    if !fought >= lost_after then Error "no battle found"
    else (
      note "find";
      Ok ())
  in
  let steps : Farm.game_steps =
    {
      read_money = (fun () -> Ok !money);
      needs_rest = (fun () -> Ok (List.mem (!fought + 1) tired));
      rest =
        (fun () ->
          note "rest";
          Ok ());
      find_battle;
      fight;
      log = ignore;
    }
  in
  (steps, fun () -> String.trim (Buffer.contents trace))

let progress_text (p : Farm.progress) =
  Printf.sprintf "%d fought, %d won, %d earned" p.fought p.won p.earned

let result_text = function
  | Ok p -> progress_text p
  | Error (f : Farm.failure) -> f.why ^ " after " ^ progress_text f.so_far

let farm ?ends ?tired ?lost_after ?money rounds () =
  let steps, _ = fake_game_steps ?ends ?tired ?lost_after () in
  result_text (Farm.run steps { rounds; money })

let steps_taken ?tired rounds () =
  let steps, trace = fake_game_steps ?tired () in
  ignore (Farm.run steps { rounds; money = None });
  trace ()

let unread_money () =
  let steps, _ = fake_game_steps () in
  let steps = { steps with read_money = (fun () -> Error "no money shown") } in
  result_text (Farm.run steps { rounds = 3; money = None })

let () =
  Table_test.run "money_farm"
    [
      case "stops after its rounds" (farm 3) "3 fought, 3 won, 300 earned";
      case "stops once the money is earned" (farm ~money:150 9)
        "2 fought, 2 won, 200 earned";
      case "an escape is a round without money"
        (farm ~ends:[ Farm.Escaped ] 2)
        "2 fought, 1 won, 100 earned";
      case "a fallen party stops it"
        (farm ~ends:[ Farm.Won; Farm.Party_fell ] 5)
        "the party fell after 1 fought, 1 won, 100 earned";
      case "a step that fails stops it" (farm ~lost_after:1 5)
        "no battle found after 1 fought, 1 won, 100 earned";
      case "money it cannot read stops it before a battle" unread_money
        "no money shown after 0 fought, 0 won, 0 earned";
      case "rests only before the battles that need it"
        (steps_taken ~tired:[ 2 ] 3)
        "find fight rest find fight find fight";
    ]
