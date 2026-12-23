module L = Frlg_actions.Census_ledger
module F = Living_dex_file

let ( let* ) = Result.bind

let is_empty (file : F.t) species =
  List.exists
    (fun (r : F.row) -> r.species = species && r.status = F.Empty)
    file.rows

let open_stage lines have file species =
  let line = L.counted_as lines species in
  let is_line (l : L.line) = l.species = line in
  let short (s : Dex_have.short) = s.species = line in
  if not (List.exists short (Dex_have.short lines have)) then None
  else
    let also =
      Option.fold ~none:[]
        ~some:(fun (l : L.line) -> l.also)
        (List.find_opt is_line lines)
    in
    let rec after = function
      | [] -> []
      | s :: rest -> if s = species then rest else after rest
    in
    let later = if species = line then also else after also in
    List.find_opt (is_empty file) (species :: later)

let kept what = function
  | Some x -> Ok x
  | None -> Error ("the save has no " ^ what ^ " file yet")

let of_console ?dir console_id species =
  let* id = Option.to_result ~none:"the run has no console" console_id in
  let save = Census_cache.Console id in
  let* lines = Dex_needs.load_lines () in
  let* have = Result.bind (Dex_have.load ?dir save) (kept "have") in
  let* file = Result.bind (F.load ?dir save) (kept "living-dex") in
  Ok (open_stage lines have file species)
