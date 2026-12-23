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
let waits trades species there shiny =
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

let stored ~trades (r : row) held shiny =
  let there = Some held in
  let waits = waits trades r.species there shiny in
  (* A plan stores the slot's shiny: with no star read it counts as one. *)
  let as_read = if shiny = None then Some true else shiny in
  let status = status_of ~borrowed:[] r.species there as_read waits in
  { r with there; shiny; waits; status }

let row ~trades ~borrowed entries species (s : P.slot) =
  let held = List.find_opt (at s) entries in
  let there = Option.bind held (fun (e : E.entry) -> e.species) in
  let shiny = Option.bind held (fun (e : E.entry) -> e.shiny) in
  let waits = waits trades species there shiny in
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

module J = Json_field

(* A field that is [null] when unknown. *)
let nullable key fields read =
  match J.find key fields with
  | None | Some `Null -> Ok None
  | Some v -> Result.map Option.some (read v)

let null_string ~where key fields =
  nullable key fields (function
    | `String s -> Ok s
    | _ -> J.error "%s%s is not a string or null" where key)

let null_bool ~where key fields =
  nullable key fields (function
    | `Bool b -> Ok b
    | _ -> J.error "%s%s is not true, false or null" where key)

let status_of_json ~where fields =
  let* status = J.string ~where "status" fields in
  match status with
  | "filled" -> Ok Filled
  | "waiting" -> Ok Waiting
  | "empty" -> Ok Empty
  | "other" -> Ok Other
  | "borrowed" ->
      let* w = J.string ~where "where" fields in
      Result.map
        (fun w -> Borrowed w)
        (Result.map_error (fun e -> where ^ e) (B.where_of_string w))
  | s -> J.error "%sstatus %S is not known" where s

let row_of_json ~where i json =
  let where = J.item_where where "slots" i in
  let* fields = J.as_object where json in
  let* box = J.int ~where "box" fields in
  let* pos = J.int ~where "pos" fields in
  let* species = J.string ~where "species" fields in
  let* there = null_string ~where "there" fields in
  let* shiny = null_bool ~where "shiny" fields in
  let* waits = null_string ~where "waits" fields in
  let* status = status_of_json ~where fields in
  Ok { box; pos; species; there; shiny; waits; status }

let of_json ~where json =
  let* fields = J.as_object where json in
  let* f = J.string ~where "format" fields in
  if f <> format then J.error "%sformat is %S, not %S" where f format
  else
    let* save = J.string ~where "save" fields in
    let* updated_at = J.string ~where "updated_at" fields in
    let* from = J.string ~where "from" fields in
    let* stale_since = null_string ~where "stale_since" fields in
    let* slots = J.field ~where "slots" fields in
    let* rows =
      match slots with
      | `List items -> J.mapi_list (row_of_json ~where) items
      | _ -> J.error "%sslots is not a list" where
    in
    Ok { save; updated_at; from; stale_since; rows }

let load ?dir save =
  let file = path ?dir save in
  if not (Sys.file_exists file) then Ok None
  else
    let* json = Repo_io.Json_file.read file in
    Result.map Option.some (of_json ~where:(file ^ ": ") json)

let write ?dir save t =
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
