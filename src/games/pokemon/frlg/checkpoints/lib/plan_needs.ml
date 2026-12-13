module P = Pokemon_engine.Plan
module A = Frlg_actions
open Need

type acc = {
  members : (string * string) list;
      (** needed, with the action; newest first *)
  brought : string list;
  money : (int * string) list;
  items : (string * string) list;  (** needed, one per use *)
  bought : (string * int) list;  (** bought or picked up, not yet used *)
  knows : (string * string) list;  (** field move, action; newest first *)
  badges : (string * string) list;  (** badge, action; newest first *)
  deposits : (string * string) list;
      (** the save's members stored, with the action; newest first *)
  without_mail : string option;
      (** the first action storing the member holding no Mail *)
  capture_extras : Need.t list;
      (** RNG and capture needs ({!Capture_needs.add_extra}), newest first *)
}

let empty =
  {
    members = [];
    brought = [];
    money = [];
    items = [];
    bought = [];
    knows = [];
    badges = [];
    deposits = [];
    without_mail = None;
    capture_extras = [];
  }

(* Any member that knows Cut cuts, and the first that knows Fly flies: some
   member must know the move. *)
let field_move_users = A.Action_args.field_move_users

let use_move action acc move =
  if List.mem_assoc move acc.knows then acc
  else { acc with knows = (move, action) :: acc.knows }

let field_move action acc =
  use_move action acc (List.assoc action field_move_users)

let use_badge action acc =
  match A.Action_args.badge_needed action with
  | Some badge when not (List.mem_assoc badge acc.badges) ->
      { acc with badges = (badge, action) :: acc.badges }
  | _ -> acc

let bring species acc = { acc with brought = species @ acc.brought }

let use_member action acc species =
  if List.mem species acc.brought || List.mem_assoc species acc.members then acc
  else { acc with members = (species, action) :: acc.members }

let use_action_member action acc = function
  | A.Action_args.Species s -> use_member action acc s
  | A.Action_args.Slot _ -> acc

(* A member the save holds, stored: it must hold no Mail. *)
let deposit action acc species =
  if List.mem species acc.brought || List.mem_assoc species acc.deposits then
    acc
  else { acc with deposits = (species, action) :: acc.deposits }

let use_item action acc item =
  match List.assoc_opt item acc.bought with
  | Some n when n > 0 ->
      { acc with bought = (item, n - 1) :: List.remove_assoc item acc.bought }
  | _ -> { acc with items = (item, action) :: acc.items }

let rec use_items action acc item count =
  if count <= 0 then acc
  else use_items action (use_item action acc item) item (count - 1)

let gain acc (item, quantity) =
  let had = Option.value (List.assoc_opt item acc.bought) ~default:0 in
  {
    acc with
    bought = (item, had + quantity) :: List.remove_assoc item acc.bought;
  }

let mart stocks (t : A.Mart_plan.t) acc =
  let stock = Option.value (A.Mart_plan.stock stocks t.map) ~default:[] in
  let buys = A.Mart_plan.buys stock t in
  let cost = List.fold_left (fun s b -> s + Shop_order.cost b) 0 buys in
  let lines =
    List.map (fun (l : A.Mart_plan.line) -> (l.line_item, l.quantity)) t.lines
  in
  List.fold_left gain { acc with money = (cost, "mart") :: acc.money } lines

(* An item used only if held is no start need: the event goes on without it. *)
let use_request action acc item on if_held =
  let acc = Option.fold ~none:acc ~some:(use_action_member action acc) on in
  if if_held then acc else use_item action acc item

let of_request stocks action acc : A.Action_requests.t -> acc = function
  | Mart t -> mart stocks t acc
  | Use_item { item; on; if_held } -> use_request action acc item on if_held
  | Give_bag_item { item; to_ } ->
      use_item action (use_action_member action acc to_) item
  | Party_swap (By_species (s, _)) -> use_member action acc s
  | Party_swap (By_identity (id, _)) ->
      let acc =
        Option.fold ~none:acc ~some:(use_member action acc) id.species
      in
      List.fold_left (fun acc m -> use_move action acc m) acc id.knows
  | Mart_sell s -> use_item action acc s.item
  | Party_swap (Slots _) | Read_caught _ -> acc
  | Buy_coins purchase ->
      {
        acc with
        money = (A.Game_corner.most_yen purchase, action) :: acc.money;
      }
  | Ingame_trade { offer; receive } ->
      bring (Option.to_list receive) (use_member action acc offer)
  | Cut_tree _ | Surf -> field_move action (use_badge action acc)
  | Verify_mail_glitch member -> use_action_member action acc member
  | Pc_deposit (Holding_no_mail, _) ->
      let first = Option.value acc.without_mail ~default:action in
      { acc with without_mail = Some first }
  | Pc_deposit (d, _) ->
      let species = A.Action_requests.deposit_species d in
      List.fold_left (deposit action)
        (List.fold_left (use_member action) acc species)
        species
  | Pick_up_item item -> gain acc (item, 1)
  | Pc_withdraw picks -> bring (A.Pc_withdraw_steps.named picks) acc
  | Redeem_prize_mon _ | Spin_for_encounter _ | Register_item _ -> acc
  | Heal_party cfg ->
      let n =
        match cfg.slots with Some s -> max 1 (List.length s) | None -> 1
      in
      let acc = use_items action acc cfg.status_item n in
      Option.fold ~none:acc
        ~some:(fun hp -> use_items action acc hp n)
        cfg.hp_item

let of_capture ~explicit_balls ~mode action acc (plan : A.Capture_plan.t) =
  let count = Capture_needs.balls ~explicit_balls ~mode plan in
  let acc = use_items action acc plan.ball count in
  match plan.target with Species s -> bring [ s ] acc | Uncaught _ -> acc

(* duplicate_item takes nothing from the bag: it copies the item slot 1 holds,
   given before it, so an item picked up for it is not counted twice. A round gives one Retro Mail and starts only with two on the row
   (Item_duplication.min_mail): count + 1 in the bag at the start. *)
let of_duplicate action acc (member, (plan : A.Item_duplication.plan)) =
  let acc = use_action_member action acc member in
  use_items action acc "retro-mail"
    (plan.rounds + A.Item_duplication.min_mail - 1)

(* A Rare Candy or a stone; an evolution brings [into] for later actions. *)
let evolve ?into item action acc member =
  let acc = use_item action (use_action_member action acc member) item in
  bring (Option.to_list into) acc

let decode_error ~where (cause : Pokemon_engine.Failure.cause) =
  where ^ cause.detail

(* The plan is read before the member, as the pair that raised read them. *)
let decode_duplicate ~options ~where args =
  let ( let* ) = Json_field.( let* ) and ( let+ ) = Json_field.( let+ ) in
  let* plan = A.Mail_glitch_use.duplication_plan ~options ~where args in
  let+ member = A.Action_args.member ~options ~where args in
  (member, plan)

let capture_extras ~options ~shiny action args acc =
  let add = Capture_needs.add_extra ~options ~shiny action args in
  { acc with capture_extras = add acc.capture_extras }

let capture_action ~options action args acc plan =
  let shiny = A.Non_shiny_rng.is_shiny options in
  let explicit_balls =
    Json_field.has "balls" args
    || Option.is_some (Run_options.int options "balls")
  in
  let mode = Capture_needs.mode ~shiny action args in
  let plan =
    if (not shiny) && action = "wild_rng" then
      match A.Non_shiny_rng.decode_wild ~options args with
      | Ok (_, p) -> p
      | Error _ -> A.Capture_plan.apply_options options plan
    else A.Capture_plan.apply_options options plan
  in
  of_capture ~explicit_balls ~mode action acc plan

let game_action ~options stocks ~where action args acc =
  let map f r = Result.map f (Result.map_error (decode_error ~where) r) in
  match action with
  | _ when List.mem action A.Action_requests.names ->
      map
        (of_request stocks action acc)
        (A.Action_requests.decode ~options stocks action args)
  | _ when List.mem_assoc action field_move_users ->
      Ok (field_move action (use_badge action acc))
  | "capture" | "wild_rng" | "static_rng" ->
      map (capture_action ~options action args acc) (A.Capture_plan.decode args)
  (* Its species is the gift's, read for the fossil; nobody in the party. *)
  | "revive_fossil" -> Ok acc
  | "gift_rng" ->
      let decode ~where a = Json_field.string ~where "species" a in
      map (fun s -> bring [ s ] acc) (A.Action_args.decode ~action decode args)
  | "duplicate_item" ->
      map (of_duplicate action acc)
        (A.Action_args.decode ~action (decode_duplicate ~options) args)
  | "use_rare_candy" ->
      map
        (fun (u : A.Candy_plan.use) -> evolve "rare-candy" action acc u.member)
        (A.Candy_plan.decode_use args)
  | "candy_level" ->
      map
        (fun (g : A.Candy_plan.goal) ->
          evolve ?into:g.species "rare-candy" action acc g.use.member)
        (A.Candy_plan.decode_goal args)
  | "use_evolution_stone" ->
      map
        (fun (u : A.Evolution_stone.use) ->
          evolve ?into:u.expect_species u.stone action acc u.member)
        (A.Evolution_stone.decode args)
  | "evolve_member" ->
      let item =
        Option.value ~default:"rare-candy" (Run_options.find options "item")
      in
      Ok (use_item action acc item)
  | _ ->
      map
        (List.fold_left (use_member action) acc)
        (A.Action_args.decode ~action A.Action_args.named_species args)

(* Each step of --options evolve uses its item on what the step before made. *)
let evolve_catch ~options ~where args acc =
  let step (acc, from) (s : A.Evolve_catch.step) =
    let use item = evolve ~into:s.into item "evolve_catch" acc from in
    ( Option.fold ~none:acc ~some:use (A.Evolve_catch.item s.by),
      A.Action_args.Species s.into )
  in
  match A.Evolve_catch.of_options options with
  | Error e -> Error (where ^ e)
  | Ok steps ->
      A.Action_args.(decode ~action:"evolve_catch" (member ?options:None) args)
      |> Result.map_error (decode_error ~where)
      |> Result.map (fun m -> fst (List.fold_left step (acc, m) steps))

let event ~options stocks acc (e : P.event) =
  match (e.kind, e.way) with
  | Named_action args, Some "evolve_catch" ->
      evolve_catch ~options ~where:(e.id ^ ": ") args acc
  | Named_action a, Some "roamer_catch" when A.Roamer_catch_plan.banks a ->
      Ok acc
  | Named_action args, Some action ->
      let action = Capture_needs.counted_as action in
      let shiny = A.Non_shiny_rng.is_shiny options in
      game_action ~options stocks ~where:(e.id ^ ": ") action args acc
      |> Result.map (capture_extras ~options ~shiny action args)
  | _ -> Ok acc

let party_needs before acc =
  Promised_needs.party before
  @ List.rev_map (fun (species, for_) -> Member { species; for_ }) acc.members
  @ List.rev_map (fun (species, for_) -> No_mail { species; for_ }) acc.deposits
  @ Option.fold ~none:[]
      ~some:(fun for_ -> [ Holding_no_mail { for_ } ])
      acc.without_mail
  @ List.rev_map (fun (move, for_) -> Knows_move { move; for_ }) acc.knows
  @ List.rev acc.capture_extras
  @ List.rev_map (fun (badge, for_) -> Badge { badge; for_ }) acc.badges

let money_needs before acc =
  let total = List.fold_left (fun s (n, _) -> s + n) 0 acc.money in
  let for_ = String.concat ", " (List.rev_map snd acc.money) in
  Promised_needs.money before
  @ if total > 0 then [ Money_at_least { amount = total; for_ } ] else []

(* One more use of the item, the first use's action kept. *)
let count_use l (item, for_) =
  match List.assoc_opt item l with
  | Some (n, f) -> (item, (n + 1, f)) :: List.remove_assoc item l
  | None -> (item, (1, for_)) :: l

let item_needs before acc =
  let counted = List.fold_left count_use [] (List.rev acc.items) in
  Promised_needs.items before
  @ List.rev_map
      (fun (item, (count, for_)) -> Item_at_least { item; count; for_ })
      counted

let needs ?(options = Run_options.none) stocks ~before (plan : P.t) =
  let step acc e = Result.bind acc (fun acc -> event ~options stocks acc e) in
  Result.map
    (fun acc ->
      let place =
        match plan.checkpoint.start with
        | Some (Grid { map; _ }) -> [ Place map ]
        | Some (Anywhere place_class) -> [ Anywhere_start place_class ]
        | _ -> []
      in
      party_needs before acc @ money_needs before acc @ item_needs before acc
      @ place)
    (List.fold_left step (Ok empty) plan.checkpoint.events)
