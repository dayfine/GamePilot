module Moves = Sv_motion.Stick_moves

type t = {
  runs_ms : int;
  stands : Sv_rules.Walk_args.stick_move list;
  standing : bool;
}

let stands (m : Sv_rules.Walk_args.stick_move) = m.x = 0. && m.y = 0.

let split_stands moves =
  let rec drop = function
    | m :: rest when stands m ->
        let still, runs = drop rest in
        (m :: still, runs)
    | runs -> ([], runs)
  in
  let still, runs = drop (List.rev moves) in
  (List.rev runs, List.rev still)

(* A walk that only stands has nothing to come back to. *)
let runs_then_stands moves =
  let runs, stands = split_stands moves in
  let runs, stands, standing =
    match runs with [] -> (stands, [], true) | _ :: _ -> (runs, stands, false)
  in
  ({ runs_ms = Moves.total_ms runs; stands; standing }, runs)

(* So long its source may leave it with no way before the walk fails. *)
let no_way_ms = 60_000
let then_waits moves = runs_then_stands (moves @ [ Moves.still no_way_ms ])
let ahead hold_ms = { (Moves.still hold_ms) with y = 1. }

let rec until_a_stand = function
  | m :: rest when not (stands m) ->
      let runs, rest = until_a_stand rest in
      (m :: runs, rest)
  | rest -> ([], rest)

(* Off the spot the wild one stands on. *)
let off_the_spot_ms = 1_000

let after_flee t moves ~left =
  let left = if t.standing then [] else Moves.last ~hold_ms:left moves in
  let runs, rest = until_a_stand left in
  let short = off_the_spot_ms - Moves.total_ms runs in
  then_waits (runs @ (if short > 0 then [ ahead short ] else []) @ rest)

let standing_now t =
  { runs_ms = Moves.total_ms t.stands; stands = []; standing = true }
