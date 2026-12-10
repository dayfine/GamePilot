module J = Json_field
module L = Frlg_actions.Census_ledger

let ( let* ) = Result.bind
let format = "gamepilot-living-dex-have/1"

type t = {
  save : string;
  read_at : string;
  from : string;
  shiny : (string * int) list;
  unchecked : int;
}

let default_dir () =
  Filename.concat
    (Repo_io.Repo_files.data_dir Census_cache.config_env "frlg")
    "dex"

let path ?dir save =
  let dir = Option.value dir ~default:(default_dir ()) in
  Filename.concat dir (Census_cache.key save ^ ".have.json")

let of_entries ~save ~read_at ~from entries =
  let unchecked =
    List.length
      (List.filter
         (fun (e : Frlg_actions.Box_census_steps.entry) -> e.shiny = None)
         entries)
  in
  {
    save = Census_cache.key save;
    read_at;
    from;
    shiny = L.shiny_counts [] entries;
    unchecked;
  }

(* Unix.tm counts years from 1900. *)
let tm_year_origin = 1900

let utc_now () =
  let t = Unix.gmtime (Unix.time ()) in
  Printf.sprintf "%04d-%02d-%02dT%02d:%02d:%02dZ"
    (t.tm_year + tm_year_origin)
    (t.tm_mon + 1) t.tm_mday t.tm_hour t.tm_min t.tm_sec

let to_json t =
  `Assoc
    [
      ("format", `String format);
      ("game", `String "frlg");
      ("save", `String t.save);
      ("read_at", `String t.read_at);
      ("from", `String t.from);
      ("shiny", `Assoc (List.map (fun (s, n) -> (s, `Int n)) t.shiny));
      ("unchecked", `Int t.unchecked);
    ]

let count ~where acc (species, json) =
  let* acc = acc in
  match json with
  | `Int n when n >= 0 -> Ok ((species, n) :: acc)
  | _ -> J.error "%sshiny.%s is not a count" where species

let of_json ~where json =
  let* fields = J.as_object where json in
  let* f = J.string ~where "format" fields in
  if f <> format then J.error "%sformat is %S, not %S" where f format
  else
    let* save = J.string ~where "save" fields in
    let* read_at = J.string ~where "read_at" fields in
    let* from = J.string ~where "from" fields in
    let* unchecked = J.int ~where "unchecked" fields in
    let* shiny = J.field ~where "shiny" fields in
    let* shiny = J.as_object (where ^ "shiny: ") shiny in
    let* shiny = List.fold_left (count ~where) (Ok []) shiny in
    Ok { save; read_at; from; shiny = List.sort compare shiny; unchecked }

let store ?dir save t =
  let file = path ?dir save in
  let* () = Census_cache.ensure_dir (Filename.dirname file) in
  Repo_io.Json_file.write file (to_json t)

let load ?dir save =
  let file = path ?dir save in
  if not (Sys.file_exists file) then Ok None
  else
    let* json = Repo_io.Json_file.read file in
    Result.map Option.some (of_json ~where:(file ^ ": ") json)

type short = { species : string; wanted : int; have : int }

let short lines t =
  let have_of (l : L.line) =
    List.fold_left
      (fun n (s, k) -> if L.counted_as lines s = l.species then n + k else n)
      0 t.shiny
  in
  List.filter_map
    (fun (l : L.line) ->
      let have = have_of l in
      if have < l.wanted then
        Some { species = l.species; wanted = l.wanted; have }
      else None)
    lines
