module Opts = Static_rng_options
module Trigger = Bdsp_blink_rng.Static_rng_trigger
module E = Bdsp_rng.Static_encounter

let triggered (trig : Trigger.outcome) =
  let confirm_batch_elapsed_ms =
    trig.batch_done.t_ms -. trig.plan.confirm_t_ms
  in
  Printf.sprintf
    "Triggered adv=%d (start=%d confirm=%.3fs margin=%.2fs \
     confirm_batch_elapsed=%.0fms span=%d ev=%d, %s, %s, IVs %s). Watching \
     battle intro..."
    trig.plan.hit.advances trig.plan.timeline_start_advance
    trig.plan.schedule.confirm_seconds trig.plan.schedule.gap_margin_seconds
    confirm_batch_elapsed_ms trig.plan.schedule.span
    trig.plan.schedule.events_before_confirm
    (E.shiny_name trig.plan.hit.pokemon.shiny)
    (E.nature_name trig.plan.hit.pokemon.nature)
    (E.ivs_to_string trig.plan.hit.pokemon.ivs)

let format_counts (opts : Opts.t) (plan : Trigger.plan)
    (c : Bdsp_blink_rng.Static_trigger_model.confirm_counts) =
  let reset_after = opts.target.advances_after_accept + opts.advance_offset in
  let chamber_after =
    opts.target.advances_after_chamber_confirm + opts.advance_offset
  in
  Printf.sprintf
    "Confirm models (aimed %s): adv_at_confirm reset=%d (encounter %d), \
     continuous=%d..%d (encounter %d..%d); target adv=%d"
    (Bdsp_blink_rng.Static_trigger_model.to_string plan.model)
    c.reset (c.reset + reset_after) c.chamber_low c.chamber_high
    (c.chamber_low + chamber_after)
    (c.chamber_high + chamber_after)
    plan.hit.advances

let confirm_models opts (plan : Trigger.plan) =
  Option.map (format_counts opts plan) plan.confirm_counts

let format_chamber_anchor ~species
    (a : Bdsp_blink_rng.In_chamber_reidentifier.anchor) =
  Printf.sprintf
    "Anchor locked at adv=%d (tick=%.4fs, pk_phase=[%.2f..%.2f]s). Scheduling \
     %s encounter..."
    a.advances_to_last_blink a.fitted_tick_seconds
    a.next_pokemon_blink_min_seconds a.next_pokemon_blink_max_seconds species

let format_quiet_anchor ~species (q : Trigger.quiet_anchor) =
  Printf.sprintf
    "Quiet 0PK anchor locked at adv=%d (tick=%.4fs, npcs=%d). Scheduling %s \
     encounter..."
    q.anchor_advance q.fitted_tick_seconds q.npcs species

let anchor_locked ~species = function
  | Trigger.Chamber_1pk a -> format_chamber_anchor ~species a
  | Trigger.Quiet_0pk q -> format_quiet_anchor ~species q

let found (opts : Opts.t) attempt (hit : E.hit) reading =
  Printf.sprintf "bdsp.static_rng: SHINY %s on attempt %d/%d (adv=%d, %s, %s)"
    opts.target.template.species attempt opts.max_attempts hit.advances
    (E.nature_name hit.pokemon.nature)
    (Bdsp_readers.Shiny_encounter_reader.format_reading reading)

let calibration (opts : Opts.t) attempt advance reading =
  Printf.sprintf
    "bdsp.static_rng: %s calibration battle on attempt %d (aimed at adv=%d, %s)"
    opts.target.template.species attempt advance
    (Bdsp_readers.Shiny_encounter_reader.format_reading reading)

let exhausted (opts : Opts.t) attempts last_reason =
  Printf.sprintf "bdsp.static_rng: no shiny %s after %d attempt(s) (%s)"
    opts.target.template.species attempts last_reason
