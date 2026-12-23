(* GamePilot's own: the held frame 02-egg-held saved, for 03-egg-pickup. *)

module J = Json_field

type t = {
  species : string;
  seed : int;
  advance : int;
  verified : bool;
  aim : Egg_target.aim;
}

let ( let* ) = Result.bind
let file = "egg_held_commit.json"
let seed_mask = 0xffff

let path_beside calibration =
  let calibration =
    Option.value calibration ~default:(Switch_rng_calibration.default_path ())
  in
  Filename.concat (Filename.dirname calibration) file

let to_json t =
  `Assoc
    [
      ("species", `String t.species);
      ("held_seed", `String (Printf.sprintf "%04X" t.seed));
      ("held_advance", `Int t.advance);
      ("verified", `Bool t.verified);
      ("aim", `String (Egg_target.aim_name t.aim));
    ]

let seed_of text =
  match int_of_string_opt ("0x" ^ String.trim text) with
  | Some s when s >= 0 && s <= seed_mask -> Ok s
  | _ -> Error (Printf.sprintf "held_seed is %s, not a 16-bit hex seed" text)

(* A file from before the pair aim has none: its frame was a single's. *)
let aim_of ~where o =
  let* name = J.string_opt ~where "aim" o in
  match name with
  | None -> Ok Egg_target.Single
  | Some name -> Result.map_error (( ^ ) where) (Egg_target.aim_of_name name)

let of_json json =
  let where = file ^ ": " in
  let* o = J.as_object where json in
  let* species = J.string ~where "species" o in
  let* seed_text = J.string ~where "held_seed" o in
  let* seed = seed_of seed_text in
  let* advance = J.int ~where "held_advance" o in
  let* verified = J.bool_or ~where ~default:false "verified" o in
  let* aim = aim_of ~where o in
  Ok { species; seed; advance; verified; aim }

let consoles path =
  if not (Sys.file_exists path) then Ok []
  else
    let* json = Repo_io.Json_file.read path in
    match json with
    | `Assoc fields -> (
        match List.assoc_opt "consoles" fields with
        | Some (`Assoc entries) -> Ok entries
        | None -> Ok []
        | Some _ -> Error (file ^ ": consoles must be a JSON object"))
    | _ -> Error (file ^ ": expected a JSON object")

let load ~path ~console_id =
  let* entries = consoles path in
  match List.assoc_opt console_id entries with
  | None -> Ok None
  | Some json -> Result.map Option.some (of_json json)

let record ~path ~console_id t =
  let* entries = consoles path in
  let others = List.filter (fun (id, _) -> id <> console_id) entries in
  Repo_io.Json_file.write path
    (`Assoc [ ("consoles", `Assoc (others @ [ (console_id, to_json t) ])) ])

let describe t =
  Printf.sprintf "%s held %04X advance %d (%s%s)" t.species t.seed t.advance
    (if t.verified then "verified" else "unverified")
    (match t.aim with Single -> "" | Pair -> ", for a pair")
