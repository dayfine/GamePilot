module J = Json_field
module L = Frlg_actions.Census_ledger
module E = Frlg_actions.Evolve_catch

type later = { keep : string; into : string; how : string }

type entry = {
  line : L.line;
  paths : (string * E.step list) list;
  later : later list;
}

type ledger = entry list

let ( let* ) = Result.bind
let asset = Frlg_actions.Living_dex_evolutions.asset
let format = "gamepilot-living-dex/1"
let slug s = String.lowercase_ascii (String.trim s)

type game = Firered | Leafgreen

let games = [ ("firered", Firered); ("leafgreen", Leafgreen) ]

let game_of_options options =
  match Run_options.find options L.game_option with
  | None -> Ok Firered
  | Some w -> (
      match List.assoc_opt w games with
      | Some g -> Ok g
      | None -> J.error "--options game: not firered or leafgreen: %s" w)

(* The entry's "only_in": the one game that has the line, if any. *)
let only_in ~where fields =
  let* name = J.string_opt ~where "only_in" fields in
  match name with
  | None -> Ok None
  | Some w -> (
      match List.assoc_opt w games with
      | Some g -> Ok (Some g)
      | None -> J.error "%sonly_in is %S, not firered or leafgreen" where w)

(* How a step evolves: one of a level, a stone or a trade (a held item's
   slug, or null). *)
let step_by ~where fields =
  let field k = J.find k fields in
  match (field "level", field "stone", field "trade") with
  | Some (`Int n), None, None -> Ok (E.Level n)
  | None, Some (`String s), None -> Ok (E.Stone s)
  | None, None, Some `Null -> Ok (E.Trade None)
  | None, None, Some (`String i) when List.mem i E.trade_items ->
      Ok (E.Trade (Some i))
  | None, None, Some (`String i) ->
      J.error "%strade item %S is not one of %s" where i
        (String.concat ", " E.trade_items)
  | _ ->
      J.error
        "%sneeds one of a level (an int), a stone or a trade (an item or null)"
        where

(* One "evolve" step, from the line's species or a stage reached before: the
   paths so far, this step's stage and its path added. *)
let step ~where paths (k, json) =
  let where = J.item_where where "evolve" k in
  let* fields = J.as_object where json in
  let* from = J.string ~where "from" fields in
  let* into = J.string ~where "into" fields in
  let* by = step_by ~where fields in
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

(* One "later" item: [keep] is the line's species or one of its "also". *)
let later_item ~stages ~where fields =
  let* keep = J.string ~where "keep" fields in
  let* into = J.string ~where "into" fields in
  let* how = J.string ~where "how" fields in
  if List.mem (slug keep) stages then
    Ok { keep = slug keep; into = slug into; how }
  else J.error "%skeep %s: not the line's species or one of its also" where keep

let entry ?game ~where acc (i, json) =
  let* lines = acc in
  let where = J.item_where where "needs" i in
  let* fields = J.as_object where json in
  let* species = J.string ~where "species" fields in
  let* wanted = J.int ~where "wanted" fields in
  let* also = J.list_opt ~where "also" fields in
  let* also =
    J.strings (where ^ "also") (`List (Option.value also ~default:[]))
  in
  let* only = only_in ~where fields in
  let species = slug species and also = List.map slug also in
  let* paths = evolve ~where species fields in
  let* later =
    J.records ~where "later" fields (later_item ~stages:(species :: also))
  in
  let other_game = Option.is_some game && Option.is_some only && only <> game in
  if wanted < 1 then J.error "%swanted is %d, not at least 1" where wanted
  else if List.exists (fun e -> e.line.species = species) lines then
    J.error "%s%s is listed twice" where species
  else if other_game then Ok lines
  else Ok ({ line = { L.species; wanted; also }; paths; later } :: lines)

let decode_ledger ?game ~where json =
  let* fields = J.as_object where json in
  let* f = J.string ~where "format" fields in
  if f <> format then J.error "%sformat is %S, not %S" where f format
  else
    let* needs = J.list_opt ~where "needs" fields in
    let needs =
      List.mapi (fun i j -> (i, j)) (Option.value needs ~default:[])
    in
    Result.map List.rev (List.fold_left (entry ?game ~where) (Ok []) needs)

let other = function Firered -> Leafgreen | Leafgreen -> Firered

(* A line the other game's ledger leaves out is "only_in" [game]. *)
let decode_exclusives ~game ~where json =
  let* mine = decode_ledger ~game ~where json in
  let* theirs = decode_ledger ~game:(other game) ~where json in
  let shared = List.map (fun e -> e.line.species) theirs in
  let species { line = l; _ } =
    if List.mem l.species shared then [] else l.species :: l.also
  in
  Ok (List.concat_map species mine)

let lines_of ledger = List.map (fun e -> e.line) ledger
let wanted_with_later e = e.line.wanted + List.length e.later

let totals_text ledger =
  let sum f = List.fold_left (fun n e -> n + f e) 0 ledger in
  Printf.sprintf "%d wanted, %d with the copies kept for later games"
    (sum (fun e -> e.line.wanted))
    (sum wanted_with_later)

let decode_lines ~where json = Result.map lines_of (decode_ledger ~where json)
let wanted_of lines = List.map (fun (l : L.line) -> (l.species, l.wanted)) lines
let decode ~where json = Result.map wanted_of (decode_lines ~where json)

let load_ledger ?game () =
  let* json = Repo_io.Repo_files.read_json asset in
  decode_ledger ?game ~where:(Filename.basename asset ^ ": ") json

let exclusives game =
  let* json = Repo_io.Repo_files.read_json asset in
  decode_exclusives ~game ~where:(Filename.basename asset ^ ": ") json

let exclusives_of_both game =
  let* own = exclusives game in
  Result.map
    (fun other : Dex_targets.exclusives -> { own; other })
    (exclusives (other game))

let load_lines ?game () = Result.map lines_of (load_ledger ?game ())
let load () = Result.map wanted_of (load_lines ())
