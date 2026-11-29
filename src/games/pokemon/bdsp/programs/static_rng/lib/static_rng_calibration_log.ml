module Opts = Static_rng_options
module E = Bdsp_rng.Static_encounter

let calibration_radius = 10

let log_candidate ~log ~(opts : Opts.t) ~intended (hit : E.hit) =
  let stats =
    Bdsp_rng.Rng_calibration.expected_stats hit.pokemon
      ~base_stats:opts.target.base_stats ~level:opts.target.template.level
  in
  log
    (Printf.sprintf "Calibration adv=%d (%+d) %s stats=%d/%d/%d/%d/%d/%d"
       hit.advances (hit.advances - intended)
       (E.nature_name hit.pokemon.nature)
       stats.hp stats.attack stats.defense stats.spatk stats.spdef stats.speed)

let log ~log ~opts ~base_state (hit : E.hit) =
  let intended = hit.advances in
  log "Calibration summary order: HP/Atk/Def/SpA/SpD/Spe (no EVs).";
  E.searcher base_state opts.Opts.target.template ~tsv:0
    ~synchronize_nature:None
  |> E.scan
       ~min_advances:(max 0 (intended - calibration_radius))
       ~max_advances:(intended + calibration_radius)
       ~accept:(fun _ -> true)
  |> List.iter (log_candidate ~log ~opts ~intended)
