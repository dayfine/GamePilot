open Dodge_walk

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
let runs_then_stands (setup : setup) moves =
  let runs, stands = split_stands moves in
  let runs, stands, standing =
    match (setup.planned, runs) with
    | None, _ -> (moves, [], false)
    | Some _, [] -> (stands, [], true)
    | Some _, _ :: _ -> (runs, stands, false)
  in
  ( {
      setup with
      total_ms = Timed_sticks.total_ms runs;
      recording = runs;
      stands;
      standing;
    },
    runs )

(* So long its source may leave it with no way before the walk fails. *)
let no_way_ms = 60_000

let still hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 0.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let then_waits setup moves = runs_then_stands setup (moves @ [ still no_way_ms ])
let ahead hold_ms = { (still hold_ms) with y = 1. }

(* Off the spot the wild one stands on. *)
let off_the_spot_ms = 1_000

let after_flee (setup : setup) moves ~left =
  let rest =
    if setup.standing then [] else Timed_sticks.last ~hold_ms:left moves
  in
  let short = off_the_spot_ms - Timed_sticks.total_ms rest in
  then_waits setup (if short > 0 then rest @ [ ahead short ] else rest)
