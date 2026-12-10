open Home_dex_plan

let int n = `Int n
let str s = `String s
let ints ns = `List (List.map int ns)
let games games = `List (List.map str games)
let tenths = 10.
let rounded seconds = `Float (Float.round (seconds *. tenths) /. tenths)
let interval (lo, hi) = `List [ rounded lo; rounded hi ]

let place (place : Home_box.place) =
  `Assoc [ ("box", int place.box); ("slot", int place.slot) ]

let pokemon (pokemon : Home_box.pokemon) =
  `Assoc
    [
      ("national_dex", int pokemon.national);
      ("form", str pokemon.form);
      ("games", games pokemon.games);
    ]

let observation = function
  | Home_box.Unknown -> str "unknown"
  | Empty -> `Null
  | Occupied p -> pokemon p

let target_fields (target : Dex_layout.target) =
  [
    ("section", str target.section);
    ("national_dex", int target.national);
    ("games", games target.games);
    ("destination", place target.place);
  ]

(* A range a game syncs straight from the living dex's odd boxes. *)
let odd_box_sync (sync : Dex_layout.odd_box_sync) =
  let games =
    Result.value ~default:[] (Dex_layout.section_games sync.synced_section)
  in
  `Assoc
    [
      ("section", str sync.synced_section);
      ("games", `List (List.map str games));
      ("national_dex", ints [ sync.first; sync.last ]);
      ("boxes", ints sync.odd_boxes);
    ]

let odd_boxes (selection : Dex_layout.selection) =
  ("sync_from_odd_boxes", `List (List.map odd_box_sync selection.odd_boxes))

let pokemon_at (at : Home_box.place) p =
  `Assoc [ ("box", int at.box); ("slot", int at.slot); ("pokemon", pokemon p) ]

let move (move : Spare_moves.move) =
  `Assoc
    (target_fields move.target
    @ [ ("source", pokemon_at move.source move.pokemon) ])

let blocked (b : Spare_moves.blocked) =
  `Assoc (target_fields b.target @ [ ("occupant", pokemon b.occupant) ])

let visit (visit : Batch_route.visit) =
  `Assoc
    [
      ("box", int visit.box);
      ("national_dex_order", ints visit.order);
      ("cursor_inputs", int visit.cursor_inputs);
    ]

let batch (batch : Batch_route.batch) =
  let staged (item : Batch_route.staged) =
    `Assoc
      [
        ("national_dex", int item.move.target.national);
        ("staging_slot", int item.slot);
      ]
  in
  `Assoc
    [
      ("staged", `List (List.map staged batch.staged));
      ("pickup", `List (List.map visit batch.pickup));
      ("drop", `List (List.map visit batch.drop));
      ("cursor_inputs", int (Batch_route.batch_cursor_inputs batch));
    ]

let routing (route : Batch_route.t) =
  let e = Batch_route.estimate route in
  `Assoc
    [
      ("batch_size_limit", int route.limit);
      ("batches", `List (List.map batch route.batches));
      ("baseline_cursor_inputs", int route.baseline_inputs);
      ("baseline_box_visits", int route.baseline_visits);
      ("cursor_inputs", int e.cursor_inputs);
      ("pickup_and_drop_inputs", int e.pickup_and_drop_inputs);
      ("box_visits", int e.box_visits);
      ("handling_seconds", rounded e.handling_seconds);
      ("estimated_move_seconds", interval e.move_seconds);
      ("estimated_saved_batch_seconds", interval e.saved_batch_seconds);
    ]

let plan_fields (selection : Dex_layout.selection) (moves : Spare_moves.t) route
    =
  let first, last = selection.range in
  [
    ("milestone", str selection.milestone);
    ("targets", int (List.length selection.targets));
    ("destination_boxes", ints [ first; last ]);
    ("milestone_boxes", ints selection.boxes);
    odd_boxes selection;
    ("already_placed", int moves.placed);
    ("unobserved_destination_slots", int moves.unread);
    ("available_moves", int moves.available);
    ("moves", `List (List.map move moves.moves));
    ("routing", routing route);
    ("blocked", `List (List.map blocked moves.blocked));
    ( "occupied_padding",
      `List (List.map (fun (at, p) -> pokemon_at at p) moves.padding) );
  ]

let plan selection moves route = `Assoc (plan_fields selection moves route)

let failure (f : Batch_check.failure) =
  `Assoc
    [
      ("box", int f.place.box);
      ("slot", int f.place.slot);
      ("expected", observation f.expected);
      ("observed", observation f.observed);
    ]

let checked_plan selection moves route ~batch_number (batch : Batch_route.batch)
    failures =
  let verdict =
    `Assoc
      [
        ("passed", `Bool (failures = []));
        ("batch", int batch_number);
        ("moves_checked", int (List.length batch.staged));
        ("failures", `List (List.map failure failures));
      ]
  in
  `Assoc (plan_fields selection moves route @ [ ("verification", verdict) ])

let missing (selection : Dex_layout.selection) missing =
  let one (m : Missing_targets.missing) =
    `Assoc (target_fields m.target @ [ ("occupant", observation m.occupant) ])
  in
  `Assoc
    [
      ("milestone", str selection.milestone);
      ("targets", int (List.length selection.targets));
      odd_boxes selection;
      ("missing_count", int (List.length missing));
      ("missing", `List (List.map one missing));
    ]
