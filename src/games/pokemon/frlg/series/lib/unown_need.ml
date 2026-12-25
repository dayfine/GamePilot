module E = Frlg_actions.Box_census_steps
module L = Frlg_rng.Unown_letter
module S = Frlg_actions.Unown_slots

let a = L.of_string "a"

let counts wanted (e : E.entry) =
  let letter = S.letter_at ~box:e.box ~pos:e.position in
  e.species <> Some S.unown
  ||
  match wanted with
  | Some _ -> letter = wanted
  | None -> letter = None || letter = a

let counted ~options entries =
  Frlg_actions.Unown_hunt.wanted options
  |> Result.map (fun wanted -> List.filter (counts wanted) entries)
