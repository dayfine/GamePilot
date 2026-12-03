module M = Menu_input
module Level_up = Pokemon_battle.Level_up
module F = Pokemon_engine.Failure

let ( let* ) = Result.bind

let member_at ~party ~slot : Level_up.member =
  let species =
    Option.value ~default:"?"
      (List.nth_opt (Party_roster.to_list !party) (slot - 1))
  in
  { slot; species; nickname = None }

(* Party_summary fails by raising Menu_input.Action_failed (main's contract);
   Menu_step.result turns that into a Result. *)
let read_species ~log ~slot =
  let read =
    Party_summary.read_slot ~log
      ~read_level:(fun _ -> false)
      ~read_moves:(fun _ -> false)
      ~slot
  in
  Result.map
    (fun (m : Room_policy.member) -> Some m.species)
    (Menu_step.result read)

let checked ~expect ~slot read =
  match (read, expect) with
  | None, _ ->
      Error (F.cause "no_summary" (Printf.sprintf "slot %d did not read" slot))
  | Some s, Some e when s <> e ->
      Error
        (F.cause "species_wrong"
           (Printf.sprintf "slot %d is %s, not %s" slot s e))
  | Some s, _ -> Ok s

let use_stone ~log ~party (u : Evolution_stone.use) =
  let* slot = Party_roster.resolve !party u.member in
  let* _ =
    Effects.with_probes Rare_candy_steps.probes (fun () ->
        Evolution_stone.run
          (Evolution_stone_steps.make ~log)
          ~stone:u.stone ~member:(member_at ~party ~slot))
  in
  let* read = read_species ~log ~slot in
  let* species = checked ~expect:u.expect_species ~slot read in
  log (Printf.sprintf "Stone: slot %d is now %s." slot species);
  party := Party_roster.replace !party ~slot species;
  Ok ()

let handle ~log ~party (_ : Pokemon_engine.Plan.event) args =
  let* u = Evolution_stone.decode args in
  Effects.with_probes M.probes (fun () -> use_stone ~log ~party u)

let handlers ~log ~party = [ ("use_evolution_stone", handle ~log ~party) ]
