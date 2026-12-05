open Dex_inventory

type staged = { move : move; slot : int }
type visit = { box : int; order : int list; cursor_inputs : int }
type batch = { staged : staged list; pickup : visit list; drop : visit list }

type t = {
  batches : batch list;
  baseline_inputs : int;
  baseline_visits : int;
  limit : int;
}

let default_batch_size = 10
let candidate_sizes = [ 15; 20; 25 ]
let cursor_seconds = 0.36
let pick_or_drop_seconds = 0.50
let pick_or_drop_per_move = 4
let visit_seconds = (8., 14.)
let midpoint_visit_seconds = 11.
let save_and_reopen_seconds = (30., 45.)

let position ?(game = false) slot =
  let i = slot - 1 in
  (i / columns, (i mod columns) + if game then columns else 0)

let distance (row, column) (other_row, other_column) =
  abs (row - other_row) + abs (column - other_column)

let minimum score first rest =
  List.fold_left
    (fun best item -> if score item < score best then item else best)
    first rest

let choose_stage ~optimized move = function
  | [] -> None
  | head :: rest ->
      let source = move.source.slot in
      let dest = move.target.place.slot in
      let cost slot =
        let stage = position ~game:true slot in
        (distance (position source) stage + distance stage (position dest), slot)
      in
      if optimized then Some (minimum cost head rest)
      else if source = head || List.mem source rest then Some source
      else Some head

let rec assign_staging ~optimized free = function
  | [] -> []
  | move :: rest -> (
      match choose_stage ~optimized move free with
      | None -> []
      | Some slot ->
          let free = List.filter (( <> ) slot) free in
          { move; slot } :: assign_staging ~optimized free rest)

let stage ~optimized moves = assign_staging ~optimized (range 1 capacity) moves

let endpoint ~pickup staged =
  if pickup then staged.move.source else staged.move.target.place

let positions ~pickup staged =
  let home = position (endpoint ~pickup staged).slot in
  let game = position ~game:true staged.slot in
  if pickup then (home, game) else (game, home)

let home_first = position 1

let step_cost ~pickup cursor item =
  let source, dest = positions ~pickup item in
  distance cursor source + distance source dest

let next_item ~optimized cost first rest =
  if not optimized then (first, rest)
  else
    let pending = first :: rest in
    let item = minimum cost first rest in
    (item, List.filter (fun candidate -> candidate.slot <> item.slot) pending)

let finish_visit box cursor steps visited =
  {
    box;
    order = List.rev visited;
    cursor_inputs = steps + distance cursor home_first;
  }

let rec order_visit ~optimized ~pickup box cursor steps visited = function
  | [] -> finish_visit box cursor steps visited
  | first :: rest ->
      let cost = step_cost ~pickup cursor in
      let item, remaining = next_item ~optimized cost first rest in
      let _, dest = positions ~pickup item in
      order_visit ~optimized ~pickup box dest
        (steps + cost item)
        (item.move.target.national :: visited)
        remaining

let visit ~optimized ~pickup box group =
  order_visit ~optimized ~pickup box home_first 0 [] group

let visits ~optimized ~pickup staged =
  let box item = (endpoint ~pickup item).box in
  let boxes = List.sort_uniq Int.compare (List.map box staged) in
  List.map
    (fun b ->
      visit ~optimized ~pickup b (List.filter (fun item -> box item = b) staged))
    boxes

let make_batch ~optimized moves =
  let staged = stage ~optimized moves in
  {
    staged;
    pickup = visits ~optimized ~pickup:true staged;
    drop = visits ~optimized ~pickup:false staged;
  }

let batch_visits batch = batch.pickup @ batch.drop

let count_inputs visits =
  List.fold_left (fun n visit -> n + visit.cursor_inputs) 0 visits

let choose_batch ~optimized moves =
  let baseline = make_batch ~optimized:false moves in
  if not optimized then baseline
  else
    let alternate = make_batch ~optimized:true moves in
    minimum
      (fun batch -> count_inputs (batch_visits batch))
      baseline [ alternate ]

let rec batches ~optimized size moves =
  match moves with
  | [] -> []
  | _ ->
      let group, more = split size moves in
      choose_batch ~optimized group :: batches ~optimized size more

let route ~limit moves =
  let order key =
    List.stable_sort (fun a b -> Int.compare (key a) (key b)) moves
  in
  let sources = order (fun move -> move.source.box) in
  let destinations = order (fun move -> move.target.place.box) in
  let baseline = batches ~optimized:false limit sources in
  let sizes = List.filter (( >= ) limit) (candidate_sizes @ [ limit ]) in
  let alternatives =
    List.concat_map
      (fun ordered ->
        List.map (fun size -> batches ~optimized:true size ordered) sizes)
      [ sources; destinations ]
  in
  let cost route =
    let visits = List.concat_map batch_visits route in
    (Float.of_int (count_inputs visits) *. cursor_seconds)
    +. (Float.of_int (List.length visits) *. midpoint_visit_seconds)
  in
  let baseline_visits = List.concat_map batch_visits baseline in
  let batches = minimum cost baseline alternatives in
  {
    batches;
    baseline_inputs = count_inputs baseline_visits;
    baseline_visits = List.length baseline_visits;
    limit;
  }

let int n = `Int n

let json_visit visit =
  `Assoc
    [
      ("box", int visit.box);
      ("national_dex_order", `List (List.map int visit.order));
      ("cursor_inputs", int visit.cursor_inputs);
    ]

let json_batch batch =
  let json_stage item =
    `Assoc
      [
        ("national_dex", int item.move.target.national);
        ("staging_slot", int item.slot);
      ]
  in
  `Assoc
    [
      ("staged", `List (List.map json_stage batch.staged));
      ("pickup", `List (List.map json_visit batch.pickup));
      ("drop", `List (List.map json_visit batch.drop));
      ("cursor_inputs", int (count_inputs (batch_visits batch)));
    ]

let rounded seconds = `Float (Float.round (seconds *. 10.) /. 10.)
let interval (lo, hi) = `List [ rounded lo; rounded hi ]

let json route =
  let visits = List.concat_map batch_visits route.batches in
  let cursor = count_inputs visits in
  let box_visits = List.length visits in
  let count =
    List.fold_left (fun n batch -> n + List.length batch.staged) 0 route.batches
  in
  let button_inputs = pick_or_drop_per_move * count in
  let handling =
    (Float.of_int cursor *. cursor_seconds)
    +. (Float.of_int button_inputs *. pick_or_drop_seconds)
  in
  let with_visits seconds = handling +. (Float.of_int box_visits *. seconds) in
  let move_min, move_max =
    (with_visits (fst visit_seconds), with_visits (snd visit_seconds))
  in
  let batch_count = Float.of_int (List.length route.batches) in
  let saved_min = move_min +. (batch_count *. fst save_and_reopen_seconds) in
  let saved_max = move_max +. (batch_count *. snd save_and_reopen_seconds) in
  `Assoc
    [
      ("batch_size_limit", int route.limit);
      ("batches", `List (List.map json_batch route.batches));
      ("baseline_cursor_inputs", int route.baseline_inputs);
      ("baseline_box_visits", int route.baseline_visits);
      ("cursor_inputs", int cursor);
      ("pickup_and_drop_inputs", int button_inputs);
      ("box_visits", int box_visits);
      ("handling_seconds", rounded handling);
      ("estimated_move_seconds", interval (move_min, move_max));
      ("estimated_saved_batch_seconds", interval (saved_min, saved_max));
    ]
