module J = Json_field
module L = Frlg_actions.Census_ledger
module E = Frlg_actions.Evolve_catch

type ledger = (L.line * (string * E.step list) list) list

let ( let* ) = Result.bind
let asset = "src/games/pokemon/frlg/assets/shiny_living_dex.json"
let format = "gamepilot-living-dex/1"
let slug s = String.lowercase_ascii (String.trim s)

(* One "evolve" step, from the line's species or a stage reached before: the
   paths so far, this step's stage and its path added. *)
let step ~where paths (k, json) =
  let where = J.item_where where "evolve" k in
  let* fields = J.as_object where json in
  let* from = J.string ~where "from" fields in
  let* into = J.string ~where "into" fields in
  let* by =
    match (J.find "level" fields, J.find "stone" fields) with
    | Some (`Int n), None -> Ok (E.Level n)
    | None, Some (`String s) -> Ok (E.Stone s)
    | _ -> J.error "%sneeds a level (an int) or a stone, not both" where
  in
  match List.assoc_opt (slug from) paths with
  | None ->
      J.error "%sfrom %s: not the line's species or a stage before" where from
  | Some path ->
      Ok (paths @ [ (slug into, path @ [ { E.into = slug into; by } ]) ])

let evolve ~where species fields =
  let* evolve = J.list_opt ~where "evolve" fields in
  let indexed =
    List.mapi (fun k j -> (k, j)) (Option.value evolve ~default:[])
  in
  let add acc kj = Result.bind acc (fun paths -> step ~where paths kj) in
  let later = List.filter (fun (_, path) -> path <> []) in
  Result.map later (List.fold_left add (Ok [ (species, []) ]) indexed)

let entry ~where acc (i, json) =
  let* lines = acc in
  let where = J.item_where where "needs" i in
  let* fields = J.as_object where json in
  let* species = J.string ~where "species" fields in
  let* wanted = J.int ~where "wanted" fields in
  let* also = J.list_opt ~where "also" fields in
  let* also =
    J.strings (where ^ "also") (`List (Option.value also ~default:[]))
  in
  let species = slug species in
  let* steps = evolve ~where species fields in
  if wanted < 1 then J.error "%swanted is %d, not at least 1" where wanted
  else if List.exists (fun ((l : L.line), _) -> l.species = species) lines then
    J.error "%s%s is listed twice" where species
  else Ok (({ L.species; wanted; also = List.map slug also }, steps) :: lines)

let decode_ledger ~where json =
  let* fields = J.as_object where json in
  let* f = J.string ~where "format" fields in
  if f <> format then J.error "%sformat is %S, not %S" where f format
  else
    let* needs = J.list_opt ~where "needs" fields in
    let needs =
      List.mapi (fun i j -> (i, j)) (Option.value needs ~default:[])
    in
    Result.map List.rev (List.fold_left (entry ~where) (Ok []) needs)

let decode_lines ~where json =
  Result.map (List.map fst) (decode_ledger ~where json)

let wanted_of lines = List.map (fun (l : L.line) -> (l.species, l.wanted)) lines
let decode ~where json = Result.map wanted_of (decode_lines ~where json)

let load_ledger () =
  let* json = Repo_io.Repo_files.read_json asset in
  decode_ledger ~where:(Filename.basename asset ^ ": ") json

let load_lines () = Result.map (List.map fst) (load_ledger ())
let load () = Result.map wanted_of (load_lines ())
