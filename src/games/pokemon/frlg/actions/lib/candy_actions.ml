module M = Menu_input
module Level_up = Frlg_battle.Level_up

let ( let* ) = Result.bind

(* The member as the reckoned party has it; ["?"] when it does not. *)
let member_at ~party ~slot : Level_up.member =
  let species =
    Option.value ~default:"?"
      (List.nth_opt (Party_roster.to_list !party) (slot - 1))
  in
  { slot; species; nickname = None }

let one_candy ~log ~party ~slot policy =
  Effects.with_probes Rare_candy_steps.probes (fun () ->
      Rare_candy.run
        (Rare_candy_steps.make ~log)
        policy ~member:(member_at ~party ~slot))

(* Member_level and Party_summary fail by raising Menu_input.Action_failed
   (main's contract); Menu_step.result turns that into a Result, until they
   are converted in their own PR. *)
let level ~log ~slot = Menu_step.result (fun () -> Member_level.read ~log ~slot)

let member ~log ~slot =
  Result.map
    (List.find_opt (fun (m : Room_policy.member) -> m.slot = slot))
    (Menu_step.result (Party_summary.read_all ~log))

let candy_level_game_steps ~log ~party (steps : Rare_candy.game_steps) :
    Candy_level.game_steps =
  {
    read_level = (fun ~slot -> level ~log ~slot);
    open_bag = steps.open_bag;
    use_candy =
      (fun ~slot policy ->
        Rare_candy.use_one steps policy ~member:(member_at ~party ~slot));
    close_bag = steps.close_bag;
    read_member = (fun ~slot -> member ~log ~slot);
    log;
  }

let renamed ~party ~slot species =
  party := Party_roster.replace !party ~slot species

let after_evolution ~log ~party ~slot =
  let* m = member ~log ~slot in
  Ok
    (match m with
    | Some m -> renamed ~party ~slot m.species
    | None -> log "Rare Candy: the evolved member's species did not read.")

let log_level ~log ~slot = function
  | Some l -> log (Printf.sprintf "Rare Candy: slot %d is Lv %d." slot l)
  | None -> log "Rare Candy: the level did not read."

let use_candy ~log ~party ~slot (use : Candy_plan.use) =
  let result = one_candy ~log ~party ~slot use.policy in
  log (Rare_candy.describe result);
  match result with
  | Used o ->
      let* l = level ~log ~slot in
      log_level ~log ~slot l;
      if o.evolution = Level_up.Evolved then after_evolution ~log ~party ~slot
      else Ok ()
  | Out_of_candies ->
      Error
        (Pokemon_engine.Failure.cause "out_of_candies"
           "no Rare Candy in the bag")
  | Failed why -> Error (Pokemon_engine.Failure.cause "rare_candy_failed" why)
  | Stopped cause -> Error cause

let candy_level ~log ~party ~slot goal =
  let* r =
    Effects.with_probes Rare_candy_steps.probes (fun () ->
        let steps = Rare_candy_steps.make ~log in
        Candy_level.run (candy_level_game_steps ~log ~party steps) goal ~slot)
  in
  Ok (renamed ~party ~slot r.species)

let on_member ~party decode run (_ : Pokemon_engine.Plan.event) args =
  let* v, member = decode args in
  let* slot = Party_roster.resolve !party member in
  Effects.with_probes M.probes (fun () -> run ~slot v)

let decode_use args =
  Result.map
    (fun (u : Candy_plan.use) -> (u, u.member))
    (Candy_plan.decode_use args)

let decode_goal args =
  Result.map
    (fun (g : Candy_plan.goal) -> (g, g.use.member))
    (Candy_plan.decode_goal args)

(* A goal that keeps moves finds its member on the summaries, read now, by
   the moves it keeps; the reckoned party follows the read. *)
let keeping_member ~log ~party (g : Candy_plan.goal) =
  let* read =
    Effects.with_probes M.probes (fun () ->
        Menu_step.result (Party_summary.read_all ~log))
  in
  party :=
    Party_roster.of_list
      (List.map (fun (m : Room_policy.member) -> m.species) read);
  Candy_plan.keeping_slot g.use read

let candy_level_goal ~log ~party event args =
  let* g = Candy_plan.decode_goal args in
  if g.use.policy.keep = [] then
    on_member ~party decode_goal (candy_level ~log ~party) event args
  else
    let* slot = keeping_member ~log ~party g in
    log
      (Printf.sprintf "Candy level: slot %d keeps %s." slot
         (String.concat ", " g.use.policy.keep));
    Effects.with_probes M.probes (fun () -> candy_level ~log ~party ~slot g)

let default_evolve_slot = 1
let default_evolve_count = 1
let default_evolve_max_candies = 60
let max_party_slot = 6
let max_evolve_count = 2

let evolve_with_candy ~log ~party ~slot ~evolutions =
  let policy = { Frlg_battle.Level_up_policy.decline_all with evolve = true } in
  let* r =
    Effects.with_probes Rare_candy_steps.probes (fun () ->
        let steps = Rare_candy_steps.make ~log in
        Candy_level.run_until_evolve
          (candy_level_game_steps ~log ~party steps)
          policy ~slot ~evolutions ~max_candies:default_evolve_max_candies)
  in
  Ok (renamed ~party ~slot r.species)

let evolve_with_stone ~log ~party ~slot ~stone =
  let* _ =
    Effects.with_probes Rare_candy_steps.probes (fun () ->
        Evolution_stone.run
          (Evolution_stone_steps.make ~log)
          ~stone ~member:(member_at ~party ~slot))
  in
  let* read = member ~log ~slot in
  match read with
  | None ->
      Error
        (Pokemon_engine.Failure.cause "no_summary"
           (Printf.sprintf "slot %d did not read" slot))
  | Some m ->
      log (Printf.sprintf "Evolve: slot %d is now %s." slot m.species);
      Ok (renamed ~party ~slot m.species)

let bad_evolve_arg fmt =
  Printf.ksprintf
    (fun s -> Error (Pokemon_engine.Failure.cause ~repeats:true "bad_args" s))
    fmt

let run_evolve_item ~log ~party ~slot ~evolutions item =
  if item = "rare-candy" then
    Effects.with_probes M.probes (fun () ->
        evolve_with_candy ~log ~party ~slot ~evolutions)
  else if List.mem item Evolution_stone.stones then
    Effects.with_probes M.probes (fun () ->
        evolve_with_stone ~log ~party ~slot ~stone:item)
  else bad_evolve_arg "evolve_member: unknown item %s" item

let evolve_member ~log ~party ~options (_ : Pokemon_engine.Plan.event)
    (_ : Json_field.obj) =
  let slot =
    Option.value ~default:default_evolve_slot (Run_options.int options "slot")
  in
  let item =
    Option.value ~default:"rare-candy" (Run_options.find options "item")
  in
  let evolutions =
    Option.value ~default:default_evolve_count
      (Run_options.int options "evolutions")
  in
  if slot < 1 || slot > max_party_slot then
    bad_evolve_arg "evolve_member: slot %d not in 1..%d" slot max_party_slot
  else if evolutions < 1 || evolutions > max_evolve_count then
    bad_evolve_arg "evolve_member: evolutions %d not in 1..%d" evolutions
      max_evolve_count
  else run_evolve_item ~log ~party ~slot ~evolutions item

let handlers ~log ~party ~options =
  [
    ("use_rare_candy", on_member ~party decode_use (use_candy ~log ~party));
    ("candy_level", candy_level_goal ~log ~party);
    ("evolve_member", evolve_member ~log ~party ~options);
  ]
