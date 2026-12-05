type failure = {
  place : Home_box.place;
  expected : Home_box.observation;
  observed : Home_box.observation;
}

let batch (route : Batch_route.t) n =
  let found = if n < 1 then None else List.nth_opt route.batches (n - 1) in
  match found with
  | Some batch -> Ok batch
  | None ->
      Error
        (Printf.sprintf "no batch %d (planned %d)" n
           (List.length route.batches))

let expected_slots (batch : Batch_route.batch) =
  List.concat_map
    (fun (item : Batch_route.staged) ->
      [
        (item.move.source, Home_box.Empty);
        (item.move.target.place, Home_box.Occupied item.move.pokemon);
      ])
    batch.staged

let boxes batch =
  List.sort_uniq Int.compare
    (List.map
       (fun ((place : Home_box.place), _) -> place.box)
       (expected_slots batch))

let check batch observed =
  List.filter_map
    (fun (place, expected) ->
      let found = Home_box.observe observed place in
      if found = expected then None
      else Some { place; expected; observed = found })
    (expected_slots batch)
