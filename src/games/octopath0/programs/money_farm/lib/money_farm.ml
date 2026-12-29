module Healing = Octopath0_actions.Ship_healing

type goal = { paid_rounds : int; money : int option }

type progress = {
  paid : int;
  resets : Reset_rule.reason list;
  items_used : int;
  earned : int;
}

type game_steps = {
  rest : unit -> (Healing.result, string) result;
  find_battle : unit -> (unit, string) result;
  fight : unit -> (Octopus_battle.t, string) result;
  return_to_ship : unit -> (unit, string) result;
  reset : unit -> (unit, string) result;
  log : string -> unit;
  show : goal -> progress -> unit;
}

type failure = { why : string; so_far : progress }

let ( let* ) = Result.bind
let most_resets_in_a_row = 5

let met goal progress =
  progress.paid >= goal.paid_rounds
  || Option.fold ~none:false ~some:(fun m -> progress.earned >= m) goal.money

(* From the ship through the battle, and back when it paid. *)
let try_round steps =
  let* () = steps.find_battle () in
  let* battle = steps.fight () in
  match battle.ending with
  | Given_up _ -> Ok battle
  | Paid -> Result.map (fun () -> battle) (steps.return_to_ship ())

(* One round, from the ship to the ship. Where a round that went another way
   stands is unknown, so it is reset like a battle given up. *)
let round steps =
  let battle : Octopus_battle.t =
    match try_round steps with
    | Ok battle -> battle
    | Error what -> { ending = Given_up (Lost what); fallen = 0 }
  in
  match battle.ending with
  | Paid -> Ok battle
  | Given_up _ -> Result.map (fun () -> battle) (steps.reset ())

let count progress (battle : Octopus_battle.t) =
  match battle.ending with
  | Paid -> { progress with paid = progress.paid + 1 }
  | Given_up reason -> { progress with resets = reason :: progress.resets }

(* [before] is the rest before the round, [after] the one after it. The back row
   regains SP in a battle, so the SP is what the party is short of. *)
let log_round steps goal progress (battle : Octopus_battle.t)
    ~(before : Healing.result) ~(after : Healing.result) =
  let ending =
    match battle.ending with
    | Paid -> "paid"
    | Given_up reason -> "reset, " ^ Reset_rule.text reason
  in
  let sp = Int.max 0 (before.sp_left - after.sp_found) + after.sp_spent in
  steps.log
    (Printf.sprintf
       "Round %d: %s; %d down, %d SP spent, %d items used; %d of %d rounds \
        paid, %d resets, %d money earned."
       (progress.paid + List.length progress.resets)
       ending battle.fallen sp after.items_used progress.paid goal.paid_rounds
       (List.length progress.resets)
       progress.earned)

type state = {
  progress : progress;
  rested : Healing.result;  (** the last rest *)
  start_money : int;
  row_of_resets : int;
}

let next_state steps goal now battle =
  let progress = count now.progress battle in
  match steps.rest () with
  | Error why -> Error { why; so_far = progress }
  | Ok rested ->
      let earned = rested.money - now.start_money in
      let items_used = progress.items_used + rested.items_used in
      let progress = { progress with earned; items_used } in
      log_round steps goal progress battle ~before:now.rested ~after:rested;
      steps.show goal progress;
      let row_of_resets =
        match battle.ending with
        | Octopus_battle.Paid -> 0
        | Given_up _ -> now.row_of_resets + 1
      in
      Ok { now with progress; rested; row_of_resets }

let may_go_on now =
  if now.row_of_resets >= most_resets_in_a_row then
    Error (Printf.sprintf "%d resets in a row" now.row_of_resets)
  else now.rested.fit

let rec farm steps goal now =
  let stop why = Error { why; so_far = now.progress } in
  if met goal now.progress then Ok now.progress
  else
    match Result.bind (may_go_on now) (fun () -> round steps) with
    | Error why -> stop why
    | Ok battle ->
        Result.bind (next_state steps goal now battle) (farm steps goal)

let run steps goal =
  let progress = { paid = 0; resets = []; items_used = 0; earned = 0 } in
  match steps.rest () with
  | Error why -> Error { why; so_far = progress }
  | Ok rested ->
      let start_money = rested.money in
      let progress = { progress with items_used = rested.items_used } in
      steps.show goal progress;
      farm steps goal { progress; rested; start_money; row_of_resets = 0 }
