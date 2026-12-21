module SRT = Bdsp_blink_rng.Static_rng_trigger
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module Refine = Bdsp_blink_rng.In_chamber_refinement

type t = { config : SRT.config; anchor : ICR.anchor; plan : SRT.plan }

let reset_config (tcfg : SRT.config) = { tcfg with trigger_model = Reset }

let log_final_reset ~log ~error (p : SRT.plan) =
  log
    (Printf.sprintf
       "No continuous confirm from the final anchor (%s); triggering adv=%d on \
        the reset model."
       error p.hit.advances)

(* The plan the refinement aims at and watches until: the continuous plan
   from the final anchor, else the reset fallback, else the first plan. *)
let aim ~first_plan ~continuous ~reset =
  match (continuous, reset) with
  | Ok (p : SRT.plan), _ | Error _, Ok p -> p
  | Error _, Error _ -> first_plan

let log_refinement ~log (o : Refine.outcome) =
  log
    (Printf.sprintf
       "Late refinement: %d re-identifications on the latest blinks, %d \
        unique, %s."
       o.evaluations o.matched
       (match o.kept with
       | None -> "no continuous plan for the target kept"
       | Some r -> Printf.sprintf "kept the last (%d blinks)" r.blinks))

let log_press ~log ~source (f : t) =
  let a = f.anchor in
  log
    (Printf.sprintf
       "Final press on the %s model from the %s anchor adv=%d..%d (tick=%.4fs, \
        pk_phase=[%.2f..%.2f]s): adv=%d, open at %.1fms, confirm at %.1fms."
       (Bdsp_blink_rng.Static_trigger_model.to_string f.plan.model)
       source a.advances_to_first_blink a.advances_to_last_blink
       a.fitted_tick_seconds a.next_pokemon_blink_min_seconds
       a.next_pokemon_blink_max_seconds f.plan.hit.advances f.plan.open_t_ms
       f.plan.confirm_t_ms);
  f

(* Without a refinement kept: the continuous plan from the final anchor, else
   the reset model's, as [trigger_model=reset] would have pressed. *)
let unrefined ~log tcfg anchor ~continuous ~reset =
  match (continuous, reset) with
  | Ok plan, _ -> Ok { config = tcfg; anchor; plan }
  | Error error, Ok plan ->
      log_final_reset ~log ~error plan;
      Ok { config = reset_config tcfg; anchor; plan }
  | Error _, (Error _ as e) -> e

let refined ~log settings tcfg ~first_plan anchor watch =
  let wrapped = SRT.Chamber_1pk anchor in
  let continuous = SRT.plan tcfg wrapped in
  let reset = SRT.plan (reset_config tcfg) wrapped in
  let target = aim ~first_plan ~continuous ~reset in
  let outcome =
    Refine.run ~log settings tcfg watch ~base:anchor ~target:target.hit.advances
      ~open_ms:target.open_t_ms
  in
  log_refinement ~log outcome;
  match outcome.kept with
  | Some r ->
      Ok
        (log_press ~log ~source:"refined"
           { config = tcfg; anchor = r.anchor; plan = r.plan })
  | None ->
      Result.map
        (log_press ~log ~source:"final")
        (unrefined ~log tcfg anchor ~continuous ~reset)

let refines (tcfg : SRT.config) =
  match (tcfg.trigger_model, tcfg.target.default_trigger) with
  | Continuous, Timeline_single_confirm -> true
  | Reset, _ | Continuous, Direct_no_pokemon_model -> false

let choose ~log ?(settings = Refine.default_settings) (tcfg : SRT.config)
    ~first_plan anchor watch =
  if refines tcfg then refined ~log settings tcfg ~first_plan anchor watch
  else
    let wrapped = SRT.Chamber_1pk anchor in
    Result.map
      (log_press ~log ~source:"final")
      (unrefined ~log tcfg anchor ~continuous:(SRT.plan tcfg wrapped)
         ~reset:(SRT.plan (reset_config tcfg) wrapped))
