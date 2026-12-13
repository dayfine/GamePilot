module E = Frlg_actions.Box_census_steps
module P = Frlg_actions.Living_dex_plan

let ( let* ) = Result.bind
let format = "gamepilot-living-dex/1"

type row = {
  box : int;
  pos : int;
  species : string;
  there : string option;
  shiny : bool option;
  waits : string option;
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

let row ~trades entries species (s : P.slot) =
  let held = List.find_opt (at s) entries in
  let there = Option.bind held (fun (e : E.entry) -> e.species) in
  let shiny = Option.bind held (fun (e : E.entry) -> e.shiny) in
  let waits = waits_of trades species there shiny in
  { box = s.box; pos = s.pos; species; there; shiny; waits }

let row_of ~trades entries order (species, _) =
  Option.map (row ~trades entries species) (P.living_dex_slot order species)

let of_entries ?(trades = []) order ~save ~updated_at ~from entries =
  let rows = List.filter_map (row_of ~trades entries order) order in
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
  empty : int;
  other : int;
  slots : int;
}

let filled r = r.there = Some r.species && r.shiny = Some true

let summary t =
  let count p = List.length (List.filter p t.rows) in
  let filled_n = count filled in
  let waiting = count (fun r -> r.waits <> None) in
  let empty = count (fun r -> r.there = None) in
  let slots = List.length t.rows in
  {
    filled = filled_n;
    waiting;
    empty;
    other = slots - filled_n - waiting - empty;
    slots;
  }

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
    ]

let summary_json t =
  let s = summary t in
  `Assoc
    [
      ("filled", `Int s.filled);
      ("waiting", `Int s.waiting);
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

let default_dir () =
  Filename.concat
    (Repo_io.Repo_files.data_dir Census_cache.config_env "frlg")
    "dex"

let path ?dir save =
  let dir = Option.value dir ~default:(default_dir ()) in
  Filename.concat dir (Census_cache.key save ^ ".living-dex.json")

let store ?dir save ~from entries =
  let* ledger = Dex_needs.load_ledger () in
  let t =
    of_entries ~trades:(trade_steps ledger)
      (Frlg_actions.Text_data.species_names ())
      ~save ~updated_at:(Dex_have.utc_now ()) ~from entries
  in
  let file = path ?dir save in
  let* () = Census_cache.ensure_dir (Filename.dirname file) in
  Repo_io.Json_file.write file (to_json t)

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
