open Battle_policy
module M = Menu_input
module Failure = Pokemon_engine.Failure

let fight_of args =
  match List.assoc_opt "fight" args with Some (`String s) -> s | _ -> ""

let lead_max_hp = 160

type entry_mins = {
  fr : int;
  xsp : int;
  xspe : int;
  xacc : int;
  gs : int;
  elixir : int;
}

let entry_to_list e =
  let base =
    [
      ("full-restore", e.fr);
      ("x-special", e.xsp);
      ("x-speed", e.xspe);
      ("x-accuracy", e.xacc);
      ("guard-spec", e.gs);
    ]
  in
  if e.elixir > 0 then base @ [ ("elixir", e.elixir) ] else base

(* Entry item contracts from the fork's StoryData/frlg-league-plan.json
   (contract.entry.items). *)
let fight_contracts =
  [
    ("lorelei", { fr = 9; xsp = 15; xspe = 5; xacc = 3; gs = 2; elixir = 1 });
    ("bruno", { fr = 7; xsp = 9; xspe = 5; xacc = 3; gs = 2; elixir = 1 });
    ("agatha", { fr = 6; xsp = 7; xspe = 2; xacc = 3; gs = 2; elixir = 1 });
    ("lance", { fr = 5; xsp = 4; xspe = 1; xacc = 3; gs = 2; elixir = 1 });
    ("champion", { fr = 3; xsp = 2; xspe = 1; xacc = 2; gs = 1; elixir = 0 });
  ]

let contract_entry fight =
  match List.assoc_opt fight fight_contracts with
  | Some e -> entry_to_list e
  | None -> []

let league_bag_slugs =
  [
    "full-restore";
    "super-potion";
    "full-heal";
    "antidote";
    "parlyz-heal";
    "awakening";
    "x-special";
    "x-speed";
    "x-accuracy";
    "guard-spec";
    "elixir";
    "max-elixir";
  ]

let read_league_bag ~log fight =
  let counts = ref [] in
  Bag_items.open_pocket_top Frlg_readers.Bag_screen.Items;
  List.iter
    (fun slug ->
      Bag_items.to_top ();
      match Bag_items.count_in_pocket slug with
      | Some n -> counts := (slug, n) :: !counts
      | None -> log (Printf.sprintf "League bag (%s): %s unread." fight slug))
    league_bag_slugs;
  M.close_through_fades "the bag" Frlg_readers.Bag_screen.bag_open;
  M.settle_back ~label:("league bag " ^ fight) ~log;
  List.rev !counts

let full_carry bag =
  {
    Between_fights.hp = lead_max_hp;
    max_hp = lead_max_hp;
    status = Healthy;
    bag;
  }

let status_of_party = function
  | Some Frlg_readers.Party_health.Statused -> Turn_policy.Poisoned_or_burned
  | Some Healthy | None -> Healthy

let carry_of_member bag (m : Frlg_readers.Party_health.member_health) =
  let ratio = Option.value m.hp_ratio ~default:1.0 in
  let hp = int_of_float (Float.round (ratio *. float_of_int lead_max_hp)) in
  {
    Between_fights.hp;
    max_hp = lead_max_hp;
    status = status_of_party m.status;
    bag;
  }

let lead_carry ~log ~bag fight =
  if fight = "lorelei" then full_carry bag
  else
    let steps = Party_heal.live_game_steps ~log in
    match steps.read_party_health () with
    | m :: _ -> carry_of_member bag m
    | [] -> full_carry bag

let use_on_lead ~log item =
  Party_actions.use_item ~log ~if_held:true ~item ~slot:(Some 1)

let log_contract ~log fight ~bag contract =
  List.iter
    (fun (slug, need) ->
      let have = Fight_budget.bag_count bag slug in
      log
        (Printf.sprintf "League contract (%s): %s = %d (need %d)." fight slug
           have need))
    contract

let apply_top_up ~log bag items =
  List.fold_left
    (fun acc item ->
      use_on_lead ~log item;
      Fight_budget.spend_bag acc item)
    bag items

let run_top_up ~log ~fight ~contract bag_after () =
  let bag = read_league_bag ~log fight in
  let carry = lead_carry ~log ~bag fight in
  let items =
    if fight = "lorelei" then []
    else
      Between_fights.plan ~need_elixir:(fight = "champion") ~reserve:contract
        carry
  in
  let summary =
    match items with [] -> "ready" | xs -> String.concat ", " xs
  in
  log
    (Printf.sprintf "League top-up (%s): HP %d/%d -> %s." fight carry.hp
       carry.max_hp summary);
  bag_after := apply_top_up ~log bag items

let verify_contract ~log ~fight ~bag contract =
  log_contract ~log fight ~bag contract;
  match Between_fights.check_contract ~bag ~contract with
  | Ok () -> Ok ()
  | Error missing ->
      let msg =
        Printf.sprintf "%s entry contract short: %s" fight
          (String.concat ", " missing)
      in
      Error (Failure.cause "league_entry_contract" msg)

let league_top_up (t : Checkpoint_state.t) _event args =
  let log = t.config.log in
  let fight = fight_of args in
  let contract = contract_entry fight in
  let bag_after = ref [] in
  Result.bind
    (M.run (run_top_up ~log ~fight ~contract bag_after))
    (fun () -> verify_contract ~log ~fight ~bag:!bag_after contract)

let hof_press_ms = 120
let hof_cooldown_ms = 400
let hof_max_presses = 900
let continue_wait_ms = 3000

let advance_to_load_menu ~log =
  let press_b =
    Wire.press ~hold_ms:hof_press_ms ~cooldown_ms:hof_cooldown_ms [ Wire.B ]
  in
  let press_a =
    Wire.press ~hold_ms:hof_press_ms ~cooldown_ms:hof_cooldown_ms [ Wire.A ]
  in
  let rec loop n =
    if n >= hof_max_presses then
      Error
        (Failure.cause "no_hall_of_fame"
           "Hall of Fame / credits did not reach the Load menu in time")
    else
      match Effects.read () with
      | Some m when Frlg_readers.Load_menu.load_menu_open m ->
          log "Hall of Fame: complete! Reached Load menu after credits.";
          Ok ()
      | _ ->
          let step = if n mod 4 = 3 then press_a else press_b in
          ignore (Effects.submit [ step ]);
          loop (n + 1)
  in
  loop 0

let continue_from_load_menu ~log =
  log "Hall of Fame: pressing A at Load menu to continue in Pallet Town.";
  let press_a =
    Wire.press ~hold_ms:hof_press_ms ~cooldown_ms:hof_cooldown_ms [ Wire.A ]
  in
  ignore
    (Effects.submit
       [ press_a; press_a; Wire.Wait { wait_ms = continue_wait_ms } ]);
  M.settle_back ~label:"hall of fame continue" ~log;
  Ok ()

let hall_of_fame (t : Checkpoint_state.t) _event _args =
  let log = t.config.log in
  log "Hall of Fame: advancing Oak talk, Hall of Fame recording, and credits.";
  Effects.with_probes Frlg_readers.Load_menu.probes (fun () ->
      Result.bind (advance_to_load_menu ~log) (fun () ->
          continue_from_load_menu ~log))
