open Dex_inventory

type selection = {
  range : int * int;
  targets : target list;
  boxes : int list;
  all_targets : target list;
  milestone : string;
}

type plan = { route : Dex_route.t; json : Yojson.Safe.t }

let int n = `Int n
let str s = `String s
let json_ints ns = `List (List.map int ns)
let json_games games = `List (List.map str games)

let json_place place =
  `Assoc [ ("box", int place.box); ("slot", int place.slot) ]

let json_pokemon (pokemon : pokemon) =
  `Assoc
    [
      ("national_dex", int pokemon.national);
      ("form", str pokemon.form);
      ("games", json_games pokemon.games);
    ]

let json_observation = function
  | Unknown -> str "unknown"
  | Empty -> `Null
  | Occupied pokemon -> json_pokemon pokemon

let target_fields (target : target) =
  [
    ("section", str target.section);
    ("national_dex", int target.national);
    ("games", json_games target.games);
    ("destination", json_place target.place);
  ]

let json_move move =
  let place = move.source in
  let source =
    `Assoc
      [
        ("box", int place.box);
        ("slot", int place.slot);
        ("pokemon", json_pokemon move.pokemon);
      ]
  in
  `Assoc (target_fields move.target @ [ ("source", source) ])

let selection layout start milestone =
  let* range = destination_range layout start in
  let all_targets = targets layout start in
  let* targets = milestone_targets layout all_targets milestone in
  let boxes =
    List.sort_uniq Int.compare (List.map (fun t -> t.place.box) targets)
  in
  Ok { range; targets; boxes; all_targets; milestone }

type slot_result =
  | Move of move
  | Blocked of Yojson.Safe.t
  | Placed
  | Unread
  | No_spare

type observed = {
  moves : move list;
  blocked : Yojson.Safe.t list;
  placed : int;
  unread : int;
}

let inspect boxes find_spare target =
  match observe boxes target.place with
  | Unknown -> Unread
  | Occupied pokemon when compatible target pokemon -> Placed
  | Occupied pokemon ->
      Blocked
        (`Assoc (target_fields target @ [ ("occupant", json_pokemon pokemon) ]))
  | Empty -> (
      match find_spare target with
      | Some (source, pokemon) -> Move { target; source; pokemon }
      | None -> No_spare)

let collect boxes targets =
  let find_spare = candidates boxes in
  let add result target =
    match inspect boxes find_spare target with
    | Move move -> { result with moves = move :: result.moves }
    | Blocked slot -> { result with blocked = slot :: result.blocked }
    | Placed -> { result with placed = result.placed + 1 }
    | Unread -> { result with unread = result.unread + 1 }
    | No_spare -> result
  in
  List.fold_left add
    { moves = []; blocked = []; placed = 0; unread = 0 }
    targets

let padding_slot boxes planned box slot =
  let place = { box; slot } in
  match observe boxes place with
  | Occupied pokemon when not (List.mem place planned) ->
      let fields =
        [
          ("box", int box); ("slot", int slot); ("pokemon", json_pokemon pokemon);
        ]
      in
      Some (`Assoc fields)
  | _ -> None

let padding selection boxes =
  let planned = List.map (fun target -> target.place) selection.all_targets in
  let in_box box =
    List.filter_map (padding_slot boxes planned box) (range 1 capacity)
  in
  List.concat_map in_box selection.boxes

let plan selection inventory ~limit ~batch_size =
  let* boxes = read_inventory inventory (sources @ selection.boxes) in
  let observed = collect boxes selection.targets in
  let moves = List.rev observed.moves in
  let available = List.length moves in
  let moves = fst (split (Option.value limit ~default:available) moves) in
  let route = Dex_route.route ~limit:batch_size moves in
  let first, last = selection.range in
  let json =
    `Assoc
      [
        ("milestone", str selection.milestone);
        ("targets", int (List.length selection.targets));
        ("destination_boxes", json_ints [ first; last ]);
        ("milestone_boxes", json_ints selection.boxes);
        ("already_placed", int observed.placed);
        ("unobserved_destination_slots", int observed.unread);
        ("available_moves", int available);
        ("moves", `List (List.map json_move moves));
        ("routing", Dex_route.json route);
        ("blocked", `List (List.rev observed.blocked));
        ("occupied_padding", `List (padding selection boxes));
      ]
  in
  Ok { route; json }

let audit_slot boxes target =
  match observe boxes target.place with
  | Unknown ->
      Error ("missing audit requires a reading of " ^ show_place target.place)
  | Occupied pokemon when compatible target pokemon -> Ok None
  | occupant ->
      let fields =
        target_fields target @ [ ("occupant", json_observation occupant) ]
      in
      Ok (Some (`Assoc fields))

let audit selection inventory =
  let* boxes = read_inventory inventory selection.boxes in
  let by_national (a : target) (b : target) =
    Int.compare a.national b.national
  in
  let targets = List.stable_sort by_national selection.targets in
  let* statuses = map_result (audit_slot boxes) targets in
  let missing = List.filter_map Fun.id statuses in
  Ok
    (`Assoc
       [
         ("milestone", str selection.milestone);
         ("targets", int (List.length selection.targets));
         ("missing_count", int (List.length missing));
         ("missing", `List missing);
       ])

let failure observations (place, expected) =
  let observed = observe observations place in
  let fields =
    [
      ("box", int place.box);
      ("slot", int place.slot);
      ("expected", json_observation expected);
      ("observed", json_observation observed);
    ]
  in
  if observed = expected then None else Some (`Assoc fields)

let endpoints (item : Dex_route.staged) =
  [
    (item.move.source, Empty);
    (item.move.target.place, Occupied item.move.pokemon);
  ]

let verify_batch plan batch_number inventory (batch : Dex_route.batch) =
  let wanted = List.concat_map endpoints batch.staged in
  let boxes =
    List.sort_uniq Int.compare (List.map (fun (p, _) -> p.box) wanted)
  in
  let* observations = read_inventory inventory boxes in
  let failures = List.filter_map (failure observations) wanted in
  let passed = failures = [] in
  let verdict =
    `Assoc
      [
        ("passed", `Bool passed);
        ("batch", int batch_number);
        ("moves_checked", int (List.length batch.staged));
        ("failures", `List failures);
      ]
  in
  match plan.json with
  | `Assoc fields ->
      let fields = fields @ [ ("verification", verdict) ] in
      Ok (passed, `Assoc fields)
  | _ -> Error "could not attach verification to the plan"

let verify plan ~batch_number inventory =
  let batches = plan.route.batches in
  let batch =
    if batch_number < 1 then None else List.nth_opt batches (batch_number - 1)
  in
  match batch with
  | Some batch -> verify_batch plan batch_number inventory batch
  | None ->
      Error
        (Printf.sprintf "no batch %d (planned %d)" batch_number
           (List.length batches))
