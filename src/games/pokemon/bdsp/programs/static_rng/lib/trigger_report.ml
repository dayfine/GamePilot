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
