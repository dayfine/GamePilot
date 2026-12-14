module E = Frlg_actions.Box_census_steps
module P = Frlg_actions.Living_dex_plan
module B = Living_dex_borrowed

let ( let* ) = Result.bind

(* The file: {"format", "game", "save", "updated_at", "from", "stale_since",
   "summary": {"owned", "filled", "waiting", "borrowed", "empty", "other",
   "slots"}, "slots": [{"box", "pos", "species", "there", "shiny", "waits",
   "status", "where"}]}. *)
let format = "gamepilot-living-dex/1"

type status = Filled | Waiting | Borrowed of B.where | Empty | Other

type row = {
  box : int;
  pos : int;
  species : string;
  there : string option;
  shiny : bool option;
  waits : string option;
  status : status;
}

type t = {
  save : string;
  updated_at : string;
  from : string;
  stale_since : string option;
  rows : row list;
}

let link_trade = "link trade"

let trade_step (from, acc) (s : Frlg_actions.Evolve_catch.step) =
  match s.by with
  | Trade _ -> (s.into, (s.into, from) :: acc)
  | Level _ | Stone _ -> (s.into, acc)

(* Each trade evolution's stage before it, along one path: (into, from). *)
let path_trades line_species (_, steps) =
  snd (List.fold_left trade_step (line_species, []) steps)

let entry_trades (e : Dex_needs.entry) =
  List.concat_map (path_trades e.line.species) e.paths

let trade_steps ledger =
  List.sort_uniq compare (List.concat_map entry_trades ledger)

(* A slot holding its species' stage before a trade evolution, not known to be
   plain, waits for the trade. *)
let waits_of trades species there shiny =
  match there with
  | Some held when shiny <> Some false && List.mem (species, held) trades ->
      Some link_trade
  | _ -> None

let at (s : P.slot) (e : E.entry) = e.box = s.box && e.position = s.pos

let status_of ~borrowed species there shiny waits =
  match (there, List.assoc_opt species borrowed) with
  | Some held, _ when held = species && shiny = Some true -> Filled
  | _ when waits <> None -> Waiting
  | _, Some where -> Borrowed where
  | None, None -> Empty
  | Some _, None -> Other

let row ~trades ~borrowed entries species (s : P.slot) =
  let held = List.find_opt (at s) entries in
  let there = Option.bind held (fun (e : E.entry) -> e.species) in
  let shiny = Option.bind held (fun (e : E.entry) -> e.shiny) in
  let waits = waits_of trades species there shiny in
  let status = status_of ~borrowed species there shiny waits in
  { box = s.box; pos = s.pos; species; there; shiny; waits; status }

let row_of ~trades ~borrowed entries order (species, _) =
  Option.map
    (row ~trades ~borrowed entries species)
    (P.living_dex_slot order species)

let of_entries ?(trades = []) ?(borrowed = []) order ~save ~updated_at ~from
    entries =
  let rows = List.filter_map (row_of ~trades ~borrowed entries order) order in
  {
    save = Census_cache.key save;
    updated_at;
    from;
    stale_since = None;
    rows = List.sort (fun a b -> compare (a.box, a.pos) (b.box, b.pos)) rows;
  }

type summary = {
  filled : int;
  waiting : int;
  borrowed : int;
  empty : int;
  other : int;
  slots : int;
}

let summary t =
  let count p = List.length (List.filter (fun r -> p r.status) t.rows) in
  {
    filled = count (( = ) Filled);
    waiting = count (( = ) Waiting);
    borrowed = count (function Borrowed _ -> true | _ -> false);
    empty = count (( = ) Empty);
    other = count (( = ) Other);
    slots = List.length t.rows;
  }

let status_to_string = function
  | Filled -> "filled"
  | Waiting -> "waiting"
  | Borrowed _ -> "borrowed"
  | Empty -> "empty"
  | Other -> "other"

let opt f = function Some v -> f v | None -> `Null

let row_json r =
  `Assoc
    [
      ("box", `Int r.box);
      ("pos", `Int r.pos);
      ("species", `String r.species);
      ("there", opt (fun s -> `String s) r.there);
      ("shiny", opt (fun b -> `Bool b) r.shiny);
      ("waits", opt (fun s -> `String s) r.waits);
      ("status", `String (status_to_string r.status));
      ( "where",
        match r.status with
        | Borrowed w -> `String (B.where_to_string w)
        | _ -> `Null );
    ]

let summary_json t =
  let s = summary t in
  `Assoc
    [
      ("owned", `Int (s.filled + s.borrowed));
      ("filled", `Int s.filled);
      ("waiting", `Int s.waiting);
      ("borrowed", `Int s.borrowed);
      ("empty", `Int s.empty);
      ("other", `Int s.other);
      ("slots", `Int s.slots);
    ]

let to_json t =
  `Assoc
    [
      ("format", `String format);
      ("game", `String "frlg");
      ("save", `String t.save);
      ("updated_at", `String t.updated_at);
      ("from", `String t.from);
      ("stale_since", opt (fun s -> `String s) t.stale_since);
      ("summary", summary_json t);
      ("slots", `List (List.map row_json t.rows));
    ]

let path ?dir save = Dex_folder.path ?dir save ~suffix:".living-dex.json"

(* The borrowed entries a census settles: back in their slot, or seen in the
   party. *)
let settled ?dir save t entries =
  let* borrowed = B.load ?dir save in
  let filled species =
    List.exists (fun r -> r.species = species && r.status = Filled) t.rows
  in
  let after = B.settle ~filled entries borrowed in
  let* () = if after = borrowed then Ok () else B.store ?dir save after in
  Ok after

let store ?dir save ~from entries =
  let* ledger = Dex_needs.load_ledger () in
  let build borrowed =
    of_entries ~trades:(trade_steps ledger) ~borrowed
      (Frlg_actions.Text_data.species_names ())
      ~save ~updated_at:(Dex_have.utc_now ()) ~from entries
  in
  let* borrowed = settled ?dir save (build []) entries in
  let file = path ?dir save in
  let* () = Census_cache.ensure_dir (Filename.dirname file) in
  Repo_io.Json_file.write file (to_json (build borrowed))

let keep ?dir save ~from entries =
  let read_at = Dex_have.utc_now () in
  let* () =
    Dex_have.store ?dir save (Dex_have.of_entries ~save ~read_at ~from entries)
  in
  store ?dir save ~from entries

let mark_stale ?dir save =
  let file = path ?dir save in
  if not (Sys.file_exists file) then Ok ()
  else
    let* json = Repo_io.Json_file.read file in
    match json with
    | `Assoc fields ->
        let fields = List.remove_assoc "stale_since" fields in
        Repo_io.Json_file.write file
          (`Assoc (fields @ [ ("stale_since", `String (Dex_have.utc_now ())) ]))
    | _ -> Error (file ^ ": not a JSON object")
