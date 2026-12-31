let species plan =
  match Wild_rng_plan.slots plan with
  | Error _ -> None
  | Ok slots ->
      let shown (s : Frlg_rng.Wild_encounter.slot) =
        Unown_slots.shown s.species
      in
      Some
        (List.sort_uniq String.compare
           (Frlg_rng.Pokemon_generation.roamers
           @ List.map shown (Array.to_list slots)))

let read plan =
  let among = species plan in
  fun () -> Capture_steps.read_foe_species ?among ()
