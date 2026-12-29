type goal = { rounds : int; money : int option }
type battle_end = Paid | Given_up of Reset_rule.reason

type game_steps = {
  read_money : unit -> (int, string) result;
  needs_rest : unit -> (bool, string) result;
  rest : unit -> (unit, string) result;
  find_battle : unit -> (unit, string) result;
  fight : unit -> (battle_end, string) result;
  reset : unit -> (unit, string) result;
  log : string -> unit;
}

type progress = { fought : int; paid : int; earned : int }
type failure = { why : string; so_far : progress }

let ( let* ) = Result.bind

let met goal progress =
  progress.fought >= goal.rounds
  || Option.fold ~none:false ~some:(fun m -> progress.earned >= m) goal.money

let rest_if_needed steps =
  let* tired = steps.needs_rest () in
  if tired then steps.rest () else Ok ()

let fight_one steps =
  let* () = rest_if_needed steps in
  let* () = steps.find_battle () in
  let* battle_end = steps.fight () in
  match battle_end with
  | Paid -> Ok 1
  | Given_up reason ->
      steps.log (Printf.sprintf "Reset: %s." (Reset_rule.text reason));
      let* () = steps.reset () in
      Ok 0

let round steps ~start_money progress =
  let* paid = fight_one steps in
  let* money = steps.read_money () in
  Ok
    {
      fought = progress.fought + 1;
      paid = progress.paid + paid;
      earned = money - start_money;
    }

let log_progress steps goal p =
  steps.log
    (Printf.sprintf "Battle %d of %d: %d paid, %d money earned." p.fought
       goal.rounds p.paid p.earned)

let rec farm steps goal ~start_money progress =
  if met goal progress then Ok progress
  else
    match round steps ~start_money progress with
    | Error why -> Error { why; so_far = progress }
    | Ok progress ->
        log_progress steps goal progress;
        farm steps goal ~start_money progress

let run steps goal =
  let nothing = { fought = 0; paid = 0; earned = 0 } in
  match steps.read_money () with
  | Error why -> Error { why; so_far = nothing }
  | Ok start_money -> farm steps goal ~start_money nothing
