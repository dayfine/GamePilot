module PE = Pokemon_engine

let checked ~grind_cap (plan : PE.Plan.t) =
  let p = PE.Postconditions.stated plan.postconditions in
  match grind_cap with
  | None -> (p, [])
  | Some cap ->
      let capped what = Printf.sprintf "%s (grind capped at %d)" what cap in
      let skipped_knows ({ species; moves } : PE.Postconditions.knows) =
        capped (Printf.sprintf "knows %s %s" species (String.concat ", " moves))
      and skipped_level ({ species; min } : PE.Postconditions.level) =
        capped (Printf.sprintf "level %s at least %d" species min)
      in
      ( { p with knows = []; levels = [] },
        List.map skipped_knows p.knows @ List.map skipped_level p.levels )
