type goal = { rounds : int; money : int option }
type battle_end = Won | Escaped | Party_fell

type game_steps = {
  read_money : unit -> (int, string) result;
  needs_rest : unit -> (bool, string) result;
  rest : unit -> (unit, string) result;
  find_battle : unit -> (unit, string) result;
  fight : unit -> (battle_end, string) result;
  log : string -> unit;
}

type progress = { fought : int; won : int; earned : int }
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
  | Won -> Ok 1
  | Escaped -> Ok 0
  | Party_fell -> Error "the party fell"

let round steps ~start_money progress =
  let* wins = fight_one steps in
  let* money = steps.read_money () in
  Ok
    {
      fought = progress.fought + 1;
      won = progress.won + wins;
      earned = money - start_money;
    }

let log_progress steps goal p =
  steps.log
    (Printf.sprintf "Battle %d of %d: %d won, %d money earned." p.fought
       goal.rounds p.won p.earned)

let rec farm steps goal ~start_money progress =
  if met goal progress then Ok progress
  else
    match round steps ~start_money progress with
    | Error why -> Error { why; so_far = progress }
    | Ok progress ->
        log_progress steps goal progress;
        farm steps goal ~start_money progress

let run steps goal =
  let nothing = { fought = 0; won = 0; earned = 0 } in
  match steps.read_money () with
  | Error why -> Error { why; so_far = nothing }
  | Ok start_money -> farm steps goal ~start_money nothing
