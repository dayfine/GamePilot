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
