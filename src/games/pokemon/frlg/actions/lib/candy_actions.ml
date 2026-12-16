module M = Menu_input
module Level_up = Pokemon_battle.Level_up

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

let member ~log ~read_moves ~slot =
  let read =
    Party_summary.read_slot ~log
      ~read_level:(fun _ -> true)
      ~read_moves:(fun _ -> read_moves)
      ~slot
  in
  Result.map Option.some (Menu_step.result read)

let candy_level_game_steps ~log ~party ~read_moves
    (steps : Rare_candy.game_steps) : Candy_level.game_steps =
  {
    read_level = (fun ~slot -> level ~log ~slot);
    count_candies =
      (fun () -> Menu_step.result (fun () -> Bag_items.count ~log "rare-candy"));
    open_bag = steps.open_bag;
    use_candy =
      (fun ~slot policy ->
        Rare_candy.use_one steps policy ~member:(member_at ~party ~slot));
    close_bag = steps.close_bag;
    read_member = (fun ~slot -> member ~log ~read_moves ~slot);
    log;
  }

let stats_goal ~slot ~target ~candies : Candy_plan.goal =
  {
    use =
      {
        member = Action_args.Slot slot;
        policy = Pokemon_battle.Level_up_policy.decline_all;
      };
    target_level = target;
    species = None;
    moves = [];
    max_candies = candies;
  }

let feed_to ~log ~slot ~species ~target ~candies =
  let party =
    ref
      (Party_roster.of_list
         (List.init slot (fun i -> if i = slot - 1 then species else "?")))
  in
  Effects.with_probes Rare_candy_steps.probes (fun () ->
      let steps = Rare_candy_steps.make ~log in
      Candy_level.run
        (candy_level_game_steps ~log ~party ~read_moves:false steps)
        (stats_goal ~slot ~target ~candies)
        ~slot)

let candies_in_bag ~log =
  Result.map (Option.value ~default:0)
    (Menu_step.result (fun () -> Bag_items.count ~log "rare-candy"))

let feed_counted ~log ~slot ~species ~level ~max_level candies =
  let target = min max_level (level + candies) in
  log
    (Printf.sprintf "Rare Candy: %d in the bag; slot %d Lv %d -> %d." candies
       slot level target);
  if target <= level then Ok None
  else
    Result.map
      (fun (r : Candy_level.report) -> Some r.level)
      (feed_to ~log ~slot ~species ~target ~candies)

let feed_for_stats ~log ~slot ~species ~level ~max_level =
  Effects.with_probes M.probes (fun () ->
      let* candies = candies_in_bag ~log in
      feed_counted ~log ~slot ~species ~level ~max_level candies)

let renamed ~party ~slot species =
  party := Party_roster.replace !party ~slot species

let after_evolution ~log ~party ~slot =
  let* m = member ~log ~read_moves:false ~slot in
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

let candy_level ~log ~party ~slot (goal : Candy_plan.goal) =
  let read_moves = goal.moves <> [] in
  let* r =
    Effects.with_probes Rare_candy_steps.probes (fun () ->
        let steps = Rare_candy_steps.make ~log in
        Candy_level.run
          (candy_level_game_steps ~log ~party ~read_moves steps)
          goal ~slot)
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
  let policy =
    { Pokemon_battle.Level_up_policy.decline_all with evolve = true }
  in
  let* r =
    Effects.with_probes Rare_candy_steps.probes (fun () ->
        let steps = Rare_candy_steps.make ~log in
        Candy_level.run_until_evolve
          (candy_level_game_steps ~log ~party ~read_moves:false steps)
          policy ~slot ~evolutions ~max_candies:default_evolve_max_candies)
  in
  Ok (renamed ~party ~slot r.species)

let bad_evolve_arg fmt =
  Printf.ksprintf
    (fun s -> Error (Pokemon_engine.Failure.cause ~repeats:true "bad_args" s))
    fmt

let run_evolve_item ~log ~party ~slot ~evolutions item =
  if item = "rare-candy" then
    Effects.with_probes M.probes (fun () ->
        evolve_with_candy ~log ~party ~slot ~evolutions)
  else if List.mem item Evolution_stone.stones then
    let use : Evolution_stone.use =
      { stone = item; member = Action_args.Slot slot; expect_species = None }
    in
    Effects.with_probes M.probes (fun () ->
        Stone_actions.use_stone ~log ~party use)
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

let evolved_into ~party ~slot into =
  let read = List.nth_opt (Party_roster.to_list !party) (slot - 1) in
  if read = Some into then Ok ()
  else
    let is = Option.value read ~default:"empty" in
    Error
      (Pokemon_engine.Failure.cause "species_wrong"
         (Printf.sprintf "evolve_catch: slot %d is %s, not %s" slot is into))

(* One step of --options evolve on the catch in [slot], as evolve_member
   takes it (Rare Candies until it evolves, or the stone); the species read
   after it must be the step's. *)
let evolve_step ~log ~party ~slot acc (s : Evolve_catch.step) =
  let* () = acc in
  match Evolve_catch.item s.by with
  | None -> bad_evolve_arg "evolve_catch: %s evolves by a trade" s.into
  | Some item ->
      let* () = run_evolve_item ~log ~party ~slot ~evolutions:1 item in
      evolved_into ~party ~slot s.into

(* The catch is the last member of its species, as the deposit takes it. *)
let last_of ~party species =
  let slots = List.mapi (fun i s -> (i + 1, s)) (Party_roster.to_list !party) in
  match List.rev (List.filter (fun (_, s) -> s = species) slots) with
  | (slot, _) :: _ -> Ok slot
  | [] ->
      Error
        (Pokemon_engine.Failure.cause "not_in_party"
           ("evolve_catch: no " ^ species ^ " in the party"))

(* A catch that stood in for the plan's species ({!Party_roster.stand_in}) is
   not the line the option's steps evolve: it is kept as caught. *)
let evolve_species ~log ~party steps s =
  match Party_roster.standing_in !party s with
  | Some caught ->
      log
        (Printf.sprintf
           "Evolve catch: %s was caught in %s's place; kept as caught." caught s);
      Ok ()
  | None ->
      let* slot = last_of ~party s in
      List.fold_left (evolve_step ~log ~party ~slot) (Ok ()) steps

let evolve_catch ~log ~party ~options (_ : Pokemon_engine.Plan.event) args =
  let species ~where a = Json_field.string ~where "species" a in
  match Evolve_catch.of_options options with
  | Error e -> bad_evolve_arg "evolve_catch: %s" e
  | Ok [] ->
      log "Evolve catch: no --options evolve; kept as caught.";
      Ok ()
  | Ok steps ->
      let* s = Action_args.decode ~action:"evolve_catch" species args in
      evolve_species ~log ~party steps s

let handlers ~log ~party ~options =
  [
    ("use_rare_candy", on_member ~party decode_use (use_candy ~log ~party));
    ("candy_level", candy_level_goal ~log ~party);
    ("evolve_member", evolve_member ~log ~party ~options);
    ("evolve_catch", evolve_catch ~log ~party ~options);
  ]
