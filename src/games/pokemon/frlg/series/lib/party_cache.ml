open Json_field

type t = { run : string; members : Room_policy.member list }

let read_whole (m : Room_policy.member) =
  m.species <> Frlg_actions.Party_summary.unread_species
  && m.level <> None && m.moves <> None

let of_read ~run members =
  let rec known acc = function
    | m :: rest when read_whole m -> known (m :: acc) rest
    | _ -> List.rev acc
  in
  { run; members = known [] members }

let suffix = ".party.json"

let member_json (m : Room_policy.member) =
  let opt f = function Some v -> f v | None -> `Null in
  `Assoc
    [
      ("slot", `Int m.slot);
      ("species", `String m.species);
      ("level", opt (fun l -> `Int l) m.level);
      ("moves", opt (fun l -> `List (List.map (fun s -> `String s) l)) m.moves);
    ]

let to_json t =
  `Assoc
    [
      ("run", `String t.run); ("members", `List (List.map member_json t.members));
    ]

let level ~where o =
  match find "level" o with
  | None | Some `Null -> Ok None
  | Some _ -> Result.map Option.some (int ~where "level" o)

let moves ~where o =
  match find "moves" o with
  | None | Some `Null -> Ok None
  | Some j -> Result.map Option.some (strings (where ^ "moves") j)

let member_of ~where o : (Room_policy.member, string) result =
  let* slot = int ~where "slot" o in
  let* species = string ~where "species" o in
  let* level = level ~where o in
  let+ moves = moves ~where o in
  { Room_policy.slot; species; level; moves }

let of_json ~where json =
  let* o = as_object where json in
  let* run = string ~where "run" o in
  let+ members = records ~where "members" o member_of in
  { run; members }

let path ?dir save = Census_cache.beside ?dir save suffix

let store ?dir save t =
  let* () = Census_cache.ensure_folder ?dir () in
  Repo_io.Json_file.write (path ?dir save) (to_json t)

let drop ?dir save =
  let file = path ?dir save in
  Repo_io.File_io.result (fun () ->
      if Sys.file_exists file then Sys.remove file)

let mtime file =
  Repo_io.File_io.result (fun () ->
      if Sys.file_exists file then Some (Unix.stat file).st_mtime else None)

let fresh ?dir save =
  let file = path ?dir save in
  let* written = mtime file in
  match written with
  | Some w
    when List.for_all (fun t -> w > t) (Census_cache.changed_since ?dir save) ->
      let* json = Repo_io.Json_file.read file in
      Result.map Option.some (of_json ~where:(file ^ ": ") json)
  | _ -> Ok None

let after_pass ~options plan ~run t =
  {
    run;
    members = Frlg_checkpoints.Party_effects.after_plan ~options plan t.members;
  }

type use =
  | All_kept of Room_policy.member list
  | Read_after of Room_policy.member list
  | Read_all of string

let use t ~count =
  let known = List.length t.members in
  if known = 0 then Read_all "no member known"
  else if count < known then
    Read_all (Printf.sprintf "%d members known, the party shows %d" known count)
  else if count = known then All_kept t.members
  else Read_after t.members

let describe t =
  match List.length t.members with
  | 0 -> Printf.sprintf "no slot from the cache (run %s)" t.run
  | 1 -> Printf.sprintf "slot 1 from the cache (run %s)" t.run
  | n -> Printf.sprintf "slots 1-%d from the cache (run %s)" n t.run
