module R = Action_requests

type context = {
  log : string -> unit;
  party : Party_roster.t ref;
  facing : unit -> Grid_geometry.Direction.t option;
  stocks : unit -> (Mart_plan.stocks, string) result;
  options : Run_options.t;
  console_id : string option;
  open_stage : string -> (string option, string) result;
  last_box : Party_to_box.last_box;
}

let resolve ctx member =
  match Party_roster.resolve !(ctx.party) member with
  | Ok slot -> slot
  | Error cause -> raise (Menu_input.Action_failed cause)

let mart ctx (plan : Mart_plan.t) =
  let stock =
    Result.bind (ctx.stocks ()) (fun s ->
        Option.to_result
          ~none:(plan.map ^ " has no stock")
          (Mart_plan.stock s plan.map))
  in
  match stock with
  | Ok stock ->
      Mart.run ~log:ctx.log stock (Mart_plan.apply_options ctx.options plan)
  | Error e -> Menu_input.fail ~repeats:true "no_mart_stock" e

let swap_slot ctx (id : R.identity) =
  let members =
    Party_summary.read ~log:ctx.log
      ~read_level:(fun _ -> false)
      ~read_moves:(Deposit_members.read_moves [ id ])
      ()
  in
  ctx.party :=
    Party_roster.of_list
      (List.map (fun (m : Room_policy.member) -> m.species) members);
  match Deposit_members.resolve (Some members) [ id ] with
  | Ok [ { Pc_deposit_steps.slot = Some slot; _ } ] -> slot
  | Ok _ -> Menu_input.fail ~repeats:true "no_member" (R.identity_text id)
  | Error cause -> raise (Menu_input.Action_failed cause)

let swap ctx (swap : R.swap) =
  let a, b =
    match swap with
    | By_species (s, target) -> (resolve ctx (Species s), target)
    | By_identity (id, target) -> (swap_slot ctx id, target)
    | Slots (a, b) -> (a, b)
  in
  if a <> b then (
    Party_actions.swap ~log:ctx.log a b;
    ctx.party := Party_roster.swap !(ctx.party) a b)

let trade ctx offer receive =
  let party = !(ctx.party) in
  match (Party_roster.slot_of party offer, receive) with
  | None, Some r when Party_roster.slot_of party r <> None ->
      ctx.log ("Trade: " ^ r ^ " is in the party already; skipped.")
  | _ ->
      let slot = resolve ctx (Species offer) in
      Ingame_trade.trade ~log:ctx.log ~slot;
      ctx.party :=
        Party_roster.replace party ~slot (Option.value receive ~default:"?")

let read_caught ~log at_least =
  match (Trainer_card_caught.read ~log, at_least) with
  | None, _ -> Menu_input.fail "caught_unread" "the Pokedex count did not read"
  | Some n, Some least when n < least ->
      Menu_input.fail "caught_short"
        (Printf.sprintf "%d species caught, not at least %d" n least)
  | Some _, _ -> ()

(* The species of the first member whose mark is not Mail, by the party as
   read. *)
let species_in ctx i =
  match List.nth_opt (Party_roster.to_list !(ctx.party)) i with
  | Some species -> species
  | None ->
      Menu_input.fail "not_in_party"
        (Printf.sprintf "slot %d is not in the party as read" (i + 1))

(* By its slot: the member the marks were read on, not the last of its
   species. *)
let without_mail ctx =
  let marks = Mail_glitch_use.read_marks ~log:ctx.log in
  match List.find_index (fun m -> m <> Frlg_readers.Party_menu.Mail) marks with
  | None -> Menu_input.fail ~repeats:true "no_member" "every member holds Mail"
  | Some i -> Pc_deposit_steps.in_slot ~slot:(i + 1) (species_in ctx i)

(* The party's summaries read for the members a deposit names, the reckoned
   party following the read. *)
let read_for_deposit ctx identities =
  let members =
    Party_summary.read ~log:ctx.log
      ~read_level:(fun _ -> false)
      ~read_moves:(Deposit_members.read_moves identities)
      ()
  in
  ctx.party :=
    Party_roster.of_list
      (List.map (fun (m : Room_policy.member) -> m.species) members);
  members

let identified ?(read = false) ctx identities =
  let members =
    if read || Deposit_members.needs_read identities then
      Some (read_for_deposit ctx identities)
    else None
  in
  Menu_input.raise_error (Deposit_members.resolve members identities)

(* The species a deposit stores: the catch that stood in for it, when the
   plan's catch got another species ({!Party_roster.standing_in}). *)
let stored_species ctx species =
  match Party_roster.standing_in !(ctx.party) species with
  | Some caught ->
      ctx.log
        (Printf.sprintf "Deposit: %s was caught in %s's place; it goes instead."
           caught species);
      caught
  | None -> species

let deposited ctx : R.deposit -> Pc_deposit_steps.target list = function
  | Members species ->
      List.map
        (fun s -> Pc_deposit_steps.by_species (stored_species ctx s))
        species
  | Holding_no_mail -> [ without_mail ctx ]
  | Identified identities -> identified ctx identities

(* The party after the deposit: a member named by its slot leaves from that
   slot, one by species as the PC picks it. *)
let after_deposit party (targets : Pc_deposit_steps.target list) =
  let slots = Deposit_members.stored_slots targets in
  let kept =
    List.filteri
      (fun i _ -> not (List.mem (i + 1) slots))
      (Party_roster.to_list party)
  in
  List.fold_left
    (fun p (t : Pc_deposit_steps.target) ->
      if t.slot = None then Party_roster.remove p t.species else p)
    (Party_roster.of_list kept)
    targets

(* The member as the PC's screens show it: an Unown without its letter. *)
let as_shown (t : Pc_deposit_steps.target) =
  { t with species = Unown_slots.shown t.species }

(* The PC's own deposit: the first boxes with room, all or only of [boxes]. *)
let pc_deposit ?boxes ctx deposit =
  let targets = deposited ctx deposit in
  Pc_deposit.deposit_targets ?boxes ~log:ctx.log (List.map as_shown targets);
  ctx.party := after_deposit !(ctx.party) targets

(* The member in slot [c] by MOVE POKéMON ({!Party_to_box}), or the failure:
   no other box is tried. *)
let move_to_choice ctx (t : Pc_deposit_steps.target) c =
  let steps = Move_pokemon.screen_game_steps ~log:ctx.log in
  let where = Deposit_target.choice_text c in
  let store = Party_to_box.run ~log:ctx.log ~last_box:ctx.last_box steps in
  match store (as_shown t) c.Deposit_target.slot with
  | Ok k ->
      ctx.log (Printf.sprintf "%s stored in %s." t.species where);
      Ok (Pc_deposit_steps.in_slot ~slot:k t.species)
  | Error cause -> Error (Deposit_target.exact_slot_failed t where cause)

let deposit_one ctx to_ (t : Pc_deposit_steps.target) =
  let names = Text_data.species_names () in
  let stored =
    Result.bind
      (Deposit_target.choice names t.species to_)
      (move_to_choice ctx t)
  in
  match stored with
  | Ok t -> ctx.party := after_deposit !(ctx.party) [ t ]
  | Error cause -> raise (Menu_input.Action_failed cause)

(* MOVE POKéMON finds a member named by species by PKMN DATA, which may read
   no egg ({!Party_to_box}): an egg goes by its slot, the last egg on the party
   as read, as the PC's DEPOSIT picks it. *)
let slot_targets ctx : R.deposit -> Pc_deposit_steps.target list = function
  | Members [ s ] when s = Party_species.egg ->
      identified ~read:true ctx
        [ { species = Some s; slot = None; knows = [] } ]
  | deposit -> deposited ctx deposit

(* A catch that stood in goes by its own line, not the plan's. *)
let stand_in_target ctx (deposit : R.deposit) to_ =
  let stand_in =
    match deposit with
    | Members [ s ] -> Party_roster.standing_in !(ctx.party) s
    | Members _ | Holding_no_mail | Identified _ -> None
  in
  let own caught =
    let open_stage = Result.value (ctx.open_stage caught) ~default:None in
    Deposit_target.for_stand_in ~open_stage to_
  in
  Option.fold ~none:to_ ~some:own stand_in

let deposit_to ctx deposit to_ =
  let to_ = stand_in_target ctx deposit to_ in
  match slot_targets ctx deposit with
  | [ t ] -> deposit_one ctx to_ t
  | _ ->
      raise
        (Menu_input.Action_failed
           (Pokemon_engine.Failure.cause "bad_args" "to stores one member"))

let facing ctx =
  Option.value (ctx.facing ()) ~default:Grid_geometry.Direction.North

let redeem_prize_mon ctx row =
  Game_corner.redeem_prize_mon ~log:ctx.log row;
  match Game_corner.prize_coins ~options:ctx.options row with
  | Some (species, _) -> ctx.party := Party_roster.add !(ctx.party) species
  | None -> ()

let body ctx (request : R.t) () =
  let log = ctx.log in
  match request with
  | Mart plan -> mart ctx plan
  | Use_item { item; on; if_held } ->
      Party_actions.use_item ~log ~if_held ~item
        ~slot:(Option.map (resolve ctx) on)
  | Give_bag_item { item; to_ } ->
      Party_actions.give ~log ~item ~slot:(resolve ctx to_)
  | Party_swap s -> swap ctx s
  | Mart_sell s -> Mart_sell.run ~log (Mart_sell.apply_options ctx.options s)
  | Buy_coins n -> Coin_top_up.buy_coins ~log n
  | Redeem_prize_mon n -> redeem_prize_mon ctx n
  | Ingame_trade { offer; receive } -> trade ctx offer receive
  | Spin_for_encounter { max_batches } ->
      Spin_for_encounter.spin ~log ~facing:(facing ctx) ~max_batches
  | Cut_tree d -> Cut_tree.cut ~log d
  | Surf -> Surf.surf ~log
  | Pc_deposit (deposit, None) -> pc_deposit ctx deposit
  | Pc_deposit (deposit, Some (Deposit_target.Boxes boxes)) ->
      pc_deposit ~boxes ctx deposit
  | Pc_deposit (deposit, Some to_) -> deposit_to ctx deposit to_
  | Pc_withdraw w -> (
      match Box_to_party.withdraw ~log w with
      | Ok species ->
          ctx.party := List.fold_left Party_roster.add !(ctx.party) species
      | Error cause -> raise (Menu_input.Action_failed cause))
  | Verify_mail_glitch member ->
      Party_actions.verify_mail_glitch ~log
        ~who:(Action_args.member_to_string member)
        ~slot:(resolve ctx member)
  | Pick_up_item _ -> Menu_input.raise_error (Talk.pick_up ~log ())
  | Read_caught { at_least } -> read_caught ~log at_least
  | Register_item item -> Register_item.register ~log item
  | Heal_party cfg -> Party_heal.heal_party ~log cfg

let perform ctx request = Menu_input.run (body ctx request)

let handler ctx name (_ : Pokemon_engine.Plan.event) args =
  match (ctx.stocks (), name) with
  | Error e, "mart" ->
      Error (Pokemon_engine.Failure.cause ~repeats:true "no_mart_stock" e)
  | stocks, _ ->
      let stocks = Result.value stocks ~default:Mart_plan.empty in
      Result.bind (R.decode ~options:ctx.options stocks name args) (perform ctx)

let handlers ctx =
  List.map (fun name -> (name, handler ctx name)) R.names
  @ Mail_glitch_use.handlers ~log:ctx.log ~party:ctx.party ~options:ctx.options
  @ Candy_actions.handlers ~log:ctx.log ~party:ctx.party ~options:ctx.options
  @ Stone_actions.handlers ~log:ctx.log ~party:ctx.party
  @ Tyrogue_evolution_steps.handlers ~log:ctx.log ~party:ctx.party
  @ Ace_mail.handlers ~log:ctx.log ~party:ctx.party
  @ Box_rename.handlers ~log:ctx.log
  @ Box_census.handlers ~log:ctx.log
  @ Move_pokemon.handlers ~log:ctx.log
  @ Deposit_slot_check.handlers ~log:ctx.log
  @ Release_box_steps.handlers ~log:ctx.log ~options:ctx.options
  @ Living_dex_tour.handlers ~log:ctx.log ~options:ctx.options
  @ Ace_trigger.handlers ~log:ctx.log ~options:ctx.options
  @ Item_storage.handlers ~log:ctx.log
  @ Ace_code.handlers ~log:ctx.log ~options:ctx.options
  @ Ace_item.handlers ~log:ctx.log ~options:ctx.options
  @ Fossil_revival_steps.handlers ~log:ctx.log ~options:ctx.options
  @ New_game_intro.handlers ~log:ctx.log ~options:ctx.options
  @ Sid_finder.handlers ~log:ctx.log ~options:ctx.options
      ~console_id:ctx.console_id
  @ Overworld_return.handlers ~log:ctx.log
  @ Safari_retire.handlers ~log:ctx.log
  @ Talk_check.handlers ~log:ctx.log
  @ Story_pc.handlers ~log:ctx.log ~party:ctx.party
  @ Daycare_leave.handlers ~log:ctx.log ~party:ctx.party
  @ Daycare_take.handlers ~log:ctx.log ~party:ctx.party
  @ Daycare_decline_egg.handlers ~log:ctx.log
  @ Daycare_collect_egg.handlers ~log:ctx.log ~party:ctx.party
  @ Daycare_hatch_egg.handlers ~log:ctx.log ~party:ctx.party
  @ Teach_move.handlers ~log:ctx.log
  @ Relearn_move_steps.handlers ~log:ctx.log
  @ [ ("fossil", fun _ _ -> Talk.answer ~log:ctx.log ~yes:true ()) ]
