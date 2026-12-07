type staged = { move : Spare_moves.move; slot : int }
type visit = { box : int; order : int list; cursor_inputs : int }
type batch = { staged : staged list; pickup : visit list; drop : visit list }

type t = {
  batches : batch list;
  baseline_inputs : int;
  baseline_visits : int;
  limit : int;
}

let default_batch_size = 10
let smaller_batch = 15
let medium_batch = 20
let larger_batch = 25
let candidate_sizes = [ smaller_batch; medium_batch; larger_batch ]
let cursor_seconds = 0.36
let pick_or_drop_seconds = 0.50
let pick_or_drop_per_move = 4
let fastest_visit_seconds = 8.
let slowest_visit_seconds = 14.
let midpoint_visit_seconds = 11.
let fastest_save_seconds = 30.
let slowest_save_seconds = 45.
let columns = Home_box.columns

(* The cursor walks a grid of HOME's box (columns 0-5) beside the game's box
   (columns 6-11), one press per step. *)
let position ?(game = false) slot =
  let i = slot - 1 in
  (i / columns, (i mod columns) + if game then columns else 0)

let distance (row, column) (other_row, other_column) =
  abs (row - other_row) + abs (column - other_column)

let minimum score first rest =
  List.fold_left
    (fun best item -> if score item < score best then item else best)
    first rest

let rec split count items =
  match (count, items) with
  | 0, _ | _, [] -> ([], items)
  | _, value :: rest ->
      let group, remaining = split (count - 1) rest in
      (value :: group, remaining)

(* The staging slot for [move] among [free] ones: the shortest walk from source
   to target when optimized, else the slot matching the source (or the first
   free one). *)
let choose_stage ~optimized (move : Spare_moves.move) = function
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

let stage ~optimized moves =
  assign_staging ~optimized Home_box.slot_numbers moves

let endpoint ~pickup staged : Home_box.place =
  if pickup then staged.move.source else staged.move.target.place

(* Where the cursor picks the Pokémon up and where it puts it down. *)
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

(* Each box visit starts and ends on HOME's first slot; optimized, it goes to
   the nearest slot next, else in the given order. *)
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
  List.fold_left (fun n (visit : visit) -> n + visit.cursor_inputs) 0 visits

let batch_cursor_inputs batch = count_inputs (batch_visits batch)

let choose_batch ~optimized moves =
  let baseline = make_batch ~optimized:false moves in
  if not optimized then baseline
  else
    let alternate = make_batch ~optimized:true moves in
    minimum batch_cursor_inputs baseline [ alternate ]

let rec batches ~optimized size moves =
  match moves with
  | [] -> []
  | _ ->
      let group, more = split size moves in
      choose_batch ~optimized group :: batches ~optimized size more

let route_seconds route =
  let visits = List.concat_map batch_visits route in
  (Float.of_int (count_inputs visits) *. cursor_seconds)
  +. (Float.of_int (List.length visits) *. midpoint_visit_seconds)

(* The plain route keeps source order and stages each move in the game's slot
   matching its source slot. The planner also tries source or target box
   order, in each candidate batch size, and keeps the quickest of all by
   [cursor_seconds] per press and [midpoint_visit_seconds] per box visit. *)
let route ~limit moves =
  let order key =
    List.stable_sort (fun a b -> Int.compare (key a) (key b)) moves
  in
  let sources = order (fun (move : Spare_moves.move) -> move.source.box) in
  let destinations =
    order (fun (move : Spare_moves.move) -> move.target.place.box)
  in
  let baseline = batches ~optimized:false limit sources in
  let sizes = List.filter (( >= ) limit) (candidate_sizes @ [ limit ]) in
  let alternatives =
    List.concat_map
      (fun ordered ->
        List.map (fun size -> batches ~optimized:true size ordered) sizes)
      [ sources; destinations ]
  in
  let baseline_visits = List.concat_map batch_visits baseline in
  {
    batches = minimum route_seconds baseline alternatives;
    baseline_inputs = count_inputs baseline_visits;
    baseline_visits = List.length baseline_visits;
    limit;
  }

type estimate = {
  cursor_inputs : int;
  pickup_and_drop_inputs : int;
  box_visits : int;
  handling_seconds : float;
  move_seconds : float * float;
  saved_batch_seconds : float * float;
}

let estimate route =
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
    (with_visits fastest_visit_seconds, with_visits slowest_visit_seconds)
  in
  let batch_count = Float.of_int (List.length route.batches) in
  {
    cursor_inputs = cursor;
    pickup_and_drop_inputs = button_inputs;
    box_visits;
    handling_seconds = handling;
    move_seconds = (move_min, move_max);
    saved_batch_seconds =
      ( move_min +. (batch_count *. fastest_save_seconds),
        move_max +. (batch_count *. slowest_save_seconds) );
  }
