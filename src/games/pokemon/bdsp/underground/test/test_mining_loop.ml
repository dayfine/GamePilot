(* The mining wall played by Minigame_loop over the offline console
   (Mining_simulator), against Mining_solver played straight on the wall: the
   same strikes, moves, bail and items on every seeded wall. *)

open Bdsp_underground
module MM = Mining_minigame

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_true label cond = if not cond then fail label

let item_mixes =
  Mining_goal.
    [
      [ Shard_l; Other; Other ];
      [ Shard_s; Other; Other ];
      [ Other; Other ];
      [ Shard_s; Shard_s; Other; Other ];
      [ Shard_l; Shard_s; Other ];
      [ Other; Other; Other; Other ];
    ]

let goals =
  let part_way = { Mining_goal.empty_tally with shard_l = 1; shard_s = 1 } in
  [
    (Mining_goal.ramanas_all_slates, Mining_goal.empty_tally);
    (Mining_goal.Slates 2, part_way);
  ]

(* Mining_solver.decide straight on the true wall, as Mining_solver.play_wall
   does, recording each strike; a bail hammers the last struck tile (where the
   console's cursor is) until the wall is finished. *)
let solver_strikes ~goal ~tally wall =
  let rec go w cursor acc =
    if Mining_wall.is_finished w then (w, List.rev acc)
    else
      match Mining_solver.decide ~goal ~tally (Mining_wall.observe w) with
      | Mining_solver.Strike { tool; col; row } ->
          go
            (Mining_wall.strike w ~tool ~col ~row)
            (col, row) ((tool, col, row) :: acc)
      | Mining_solver.Bail_collapse ->
          let col, row = cursor in
          bail w (col, row) acc
  and bail w (col, row) acc =
    if Mining_wall.is_finished w then (w, List.rev acc)
    else
      bail
        (Mining_wall.strike w ~tool:Hammer ~col ~row)
        (col, row)
        ((Mining_wall.Hammer, col, row) :: acc)
  in
  go wall MM.start_cursor []

let play_sim ~goal ~tally wall =
  let sim = Mining_simulator.create wall in
  let announced_items = List.length (Mining_wall.all_items wall) in
  match
    Mining_loop.run ~max_steps:MM.max_moves
      (Mining_simulator.game_steps sim)
      (MM.start ~goal ~tally ~announced_items)
  with
  | Error e -> fail ("loop failed: " ^ e)
  | Ok outcome -> (sim, outcome)

let settle_of = function Mining_wall.Hammer -> 800 | Pickaxe -> 420
let bail_differs = ref 0

let check_wall ~label ~goal ~tally wall =
  let sim, outcome = play_sim ~goal ~tally wall in
  let ref_wall, ref_strikes = solver_strikes ~goal ~tally wall in
  let direct = Mining_solver.play_wall ~goal ~tally wall in
  let strikes = Mining_simulator.strikes sim in
  assert_true (label ^ ": same strikes") (strikes = ref_strikes);
  assert_true (label ^ ": moves") (outcome.steps = List.length strikes);
  (* A bail hammers where the cursor is, play_wall at (0, 0): a bail blow
     can dig out the last item at one and not the other. *)
  assert_true
    (label ^ ": moves as play_wall")
    (direct.bailed || outcome.steps = direct.moves);
  if direct.bailed && outcome.steps <> direct.moves then incr bail_differs;
  assert_true (label ^ ": bailed") (MM.bailed outcome.memory = direct.bailed);
  assert_true (label ^ ": same items")
    (Mining_wall.uncovered_items (Mining_simulator.wall sim)
    = Mining_wall.uncovered_items ref_wall);
  assert_true
    (label ^ ": a settle wait per strike")
    (Mining_simulator.waits_ms sim
    = List.map (fun (tool, _, _) -> settle_of tool) strikes);
  assert_true
    (label ^ ": game ended it")
    (outcome.ending
   = Mining_loop.Game_ended "Wall finished / collapsed dialog detected.")

let seeds = 500

let test_seeded_walls () =
  List.iteri
    (fun g (goal, tally) ->
      List.iteri
        (fun mix items ->
          for seed = 0 to seeds - 1 do
            let label = Printf.sprintf "goal %d mix %d seed %d" g mix seed in
            check_wall ~label ~goal ~tally (Mining_wall.generate ~seed ~items)
          done)
        item_mixes)
    goals;
  Printf.printf
    "%d of %d walls: a bail at the cursor, not (0, 0), ended at another blow\n"
    !bail_differs
    (seeds * List.length item_mixes * List.length goals)

let read_wall_full ~cursor:_ ~prev:_ ~announced_items ~integrity =
  let wall = Mining_wall.generate ~seed:1 ~items:[ Mining_goal.Other ] in
  { (Mining_wall.observe wall) with announced_items; integrity }

let look ?(dialog = false) ?(on_screen = true) ?gauge () =
  {
    MM.dialog_shown = dialog;
    on_mining_screen = on_screen;
    gauge_integrity = gauge;
    selected_tool = None;
    read_wall = read_wall_full;
  }

let fresh () =
  MM.start ~goal:Mining_goal.ramanas_all_slates ~tally:Mining_goal.empty_tally
    ~announced_items:3

let is_ended = function Minigame_loop.Ended _ -> true | Playing _ -> false

let test_observe_ends () =
  let m = fresh () in
  assert_true "dialog ends"
    (is_ended (MM.observe m ~step:0 (look ~dialog:true ())));
  assert_true "screen gone before 3 moves plays on"
    (not (is_ended (MM.observe m ~step:2 (look ~on_screen:false ()))));
  assert_true "screen gone after 3 moves ends"
    (is_ended (MM.observe m ~step:3 (look ~on_screen:false ())))

let test_gauge_sync () =
  let m = fresh () in
  match MM.observe m ~step:1 (look ~gauge:0 ()) with
  | Ended _ -> fail "gauge 0 ended the wall"
  | Playing obs ->
      assert_true "integrity synced to 0" (obs.integrity = 0);
      assert_true "sync noted"
        (List.mem "Crack gauge sync: local=49 -> collapsed"
           (MM.notes m ~step:1 obs Mining_solver.Bail_collapse))

let () =
  test_seeded_walls ();
  test_observe_ends ();
  test_gauge_sync ();
  print_endline "mining loop: all tests passed"
