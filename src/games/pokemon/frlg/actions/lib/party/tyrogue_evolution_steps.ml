module F = Pokemon_engine.Failure
module T = Tyrogue_evolution
module Policy = Pokemon_battle.Level_up_policy

let action = "evolve_tyrogue"
let ( let* ) = Result.bind

(* The time the star has to show once the summary is open. *)
let star_timeout_ms = 1000

let shows_star () =
  match
    Effects.await ~timeout_ms:star_timeout_ms Frlg_readers.Shiny_star.shiny
  with
  | Holds _ -> true
  | Timeout -> false

let look_at_summary ~log ~slot () =
  Summary_moves.open_summary slot;
  let shiny = shows_star () in
  let miss = Rng_miss_calibration.read_summary_miss () in
  Menu_input.close_to_overworld ~label:"summary" ~log;
  Option.map
    (fun (m : Rng_miss_calibration.summary_miss) ->
      { T.species = m.species; shiny; observation = m.observation })
    miss

let read_summary ~log ~slot =
  Effects.with_probes
    (Frlg_readers.Summary_screen.probes @ Frlg_readers.Shiny_star.probes)
    (fun () -> Menu_step.result (look_at_summary ~log ~slot))

let use_candy ~log ~slot ~evolve =
  let member : Pokemon_battle.Level_up.member =
    { slot; species = T.tyrogue; nickname = None }
  in
  let result =
    Effects.with_probes Rare_candy_steps.probes (fun () ->
        Rare_candy.run
          (Rare_candy_steps.make ~log)
          { Policy.decline_all with evolve }
          ~member)
  in
  log (Rare_candy.describe result);
  match result with
  | Used _ -> Ok ()
  | Out_of_candies -> Error (F.cause "out_of_candies" "no Rare Candy left")
  | Failed why -> Error (F.cause "rare_candy_failed" why)
  | Stopped cause -> Error cause

let use_vitamin ~log ~slot item =
  Menu_step.result (fun () ->
      Party_actions.use_item ~log ~if_held:false ~item ~slot:(Some slot))

let make ~log : T.game_steps =
  {
    read_summary = read_summary ~log;
    count_item =
      (fun item -> Menu_step.result (fun () -> Bag_items.count ~log item));
    use_candy = use_candy ~log;
    use_vitamin = use_vitamin ~log;
    log;
  }

let base_stats () =
  let found =
    Result.map
      (fun db -> Frlg_rng.Base_stats.find db T.tyrogue)
      (Frlg_rng.Base_stats.load ())
  in
  match found with
  | Ok (Some entry) -> Ok entry.base
  | Ok None -> Error (F.cause ~repeats:true "no_base_stats" T.tyrogue)
  | Error why -> Error (F.cause ~repeats:true "no_base_stats" why)

let only_one party =
  match List.filter (( = ) T.tyrogue) (Party_roster.to_list party) with
  | [] | [ _ ] -> Ok ()
  | _ ->
      Error
        (F.cause ~repeats:true "two_tyrogues"
           "the party holds two Tyrogues: put the one to keep in the PC")

let evolve_tyrogue ~log ~party (_ : Pokemon_engine.Plan.event) args =
  let member ~where args = Action_args.member ~where args in
  let* member = Action_args.decode ~action member args in
  let* () = only_one !party in
  let* slot = Party_roster.resolve !party member in
  let* base = base_stats () in
  let* () =
    Effects.with_probes Menu_input.probes (fun () ->
        T.run (make ~log) ~base ~slot)
  in
  party := Party_roster.replace !party ~slot T.hitmontop;
  Ok ()

let handlers ~log ~party = [ (action, evolve_tyrogue ~log ~party) ]
