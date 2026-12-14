module J = Json_field
module E = Box_census_steps

type line = { species : string; wanted : int; also : string list }
type have = { species : string; wanted : int; shiny : int; total : int }

let ( let* ) = Result.bind
let census_format = "gamepilot-box-census/2"
let file_name = "census.json"
let census_option = "census"

let census_declared : Run_options.declared =
  {
    key = census_option;
    value = One_of [ "run"; "reuse" ];
    presence = Default "run";
    doc =
      "run: walk every box at a PC (census_pc) before the chain to count what \
       the save holds (target=everything and missing-on-dex); reuse: the \
       save's last census, if nothing passed since";
  }

let census_pc_option = "census_pc"

let census_pc_declared : Run_options.declared =
  {
    key = census_pc_option;
    value = One_of [ "celadon"; "four-island" ];
    presence = Default "celadon";
    doc =
      "the PC the census flies to: celadon (Kanto), or four-island for a save \
       on the Sevii Islands, whose Fly map cannot reach Kanto";
  }

let game_option = "game"

let game_declared : Run_options.declared =
  {
    key = game_option;
    value = One_of [ "firered"; "leafgreen" ];
    presence = Default "firered";
    doc =
      "the save's game: the dex wants that game's version exclusives, not the \
       other's";
  }

(* The line [species] counts toward: its own, else one that lists it in
   [also], else none. *)
let line_of lines species =
  match List.find_opt (fun (l : line) -> l.species = species) lines with
  | Some l -> Some l.species
  | None ->
      Option.map
        (fun (l : line) -> l.species)
        (List.find_opt (fun (l : line) -> List.mem species l.also) lines)

let counted_as lines species =
  Option.value ~default:species (line_of lines species)

let checks lines species =
  List.exists
    (fun (l : line) -> l.species = species || List.mem species l.also)
    lines

let entries_of lines name (entries : E.entry list) =
  List.filter
    (fun (e : E.entry) -> Option.map (counted_as lines) e.species = Some name)
    entries

let have_of entries lines (l : line) =
  let mine = entries_of lines l.species entries in
  {
    species = l.species;
    wanted = l.wanted;
    shiny =
      List.length (List.filter (fun (e : E.entry) -> e.shiny = Some true) mine);
    total = List.length mine;
  }

let tally lines entries = List.map (have_of entries lines) lines

let shiny_counts lines (entries : E.entry list) =
  List.filter_map
    (fun (e : E.entry) ->
      match (e.species, e.shiny) with
      | Some s, Some true -> Some (counted_as lines s)
      | _ -> None)
    entries
  |> List.sort compare
  |> List.fold_left
       (fun acc s ->
         match acc with
         | (k, n) :: rest when k = s -> (k, n + 1) :: rest
         | _ -> (s, 1) :: acc)
       []
  |> List.rev

let have_text h =
  Printf.sprintf "%s: %d shiny of %d wanted (%d in all), %d still needed"
    h.species h.shiny h.wanted h.total
    (max 0 (h.wanted - h.shiny))

let unread entries =
  List.length
    (List.filter (fun (e : Box_census_steps.entry) -> e.species = None) entries)

let unread_text n =
  Printf.sprintf
    "%d unread (no species read: a glitch Pokémon or an egg), counted for no \
     line"
    n

let line_json (l : line) =
  `Assoc
    [
      ("species", `String l.species);
      ("wanted", `Int l.wanted);
      ("also", `List (List.map (fun s -> `String s) l.also));
    ]

let line_of_json ~where (fields : J.obj) =
  let* species = J.string ~where "species" fields in
  let* wanted = J.int ~where "wanted" fields in
  let* also = J.list_opt ~where "also" fields in
  let* also =
    J.strings (where ^ "also") (`List (Option.value also ~default:[]))
  in
  Ok { species; wanted; also }

let lines_of_args ~where fields = J.records ~where "ledger" fields line_of_json

let entry_json (e : E.entry) =
  let opt f = Option.fold ~none:`Null ~some:f in
  `Assoc
    [
      ("box", `Int e.box);
      ("walked", `Int e.walked);
      ("slot", `Int e.slot);
      ("position", `Int e.position);
      ("species", opt (fun s -> `String s) e.species);
      ("shiny", opt (fun b -> `Bool b) e.shiny);
    ]

let to_census_json entries =
  `Assoc
    [
      ("format", `String census_format);
      ("entries", `List (List.map entry_json entries));
    ]

let entry_of_json ~where (fields : J.obj) : (E.entry, string) result =
  let* box = J.int ~where "box" fields in
  let* walked = J.int ~where "walked" fields in
  let* slot = J.int ~where "slot" fields in
  let* position = J.int ~where "position" fields in
  let* species = J.string_opt ~where "species" fields in
  let shiny =
    match J.find "shiny" fields with Some (`Bool b) -> Some b | _ -> None
  in
  Ok { E.box; walked; slot; position; species; shiny }

let of_census_json ~where json =
  let* fields = J.as_object where json in
  let* f = J.string ~where "format" fields in
  if f <> census_format then
    J.error "%sformat is %S, not %S" where f census_format
  else J.records ~where "entries" fields entry_of_json

let entry_prefix = "Census entry: "
let entry_line e = entry_prefix ^ Yojson.Safe.to_string (entry_json e)

let entry_of_line line =
  let n = String.length entry_prefix in
  if String.length line > n && String.sub line 0 n = entry_prefix then
    match
      Repo_io.Json_file.of_string (String.sub line n (String.length line - n))
    with
    | Ok (`Assoc fields) -> Result.to_option (entry_of_json ~where:"" fields)
    | _ -> None
  else None

let entries_of_log lines = List.filter_map entry_of_line lines
