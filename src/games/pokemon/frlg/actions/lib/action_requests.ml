module J = Json_field

type identity = {
  species : string option;
  slot : int option;
  knows : string list;
}

type swap =
  | By_species of string * int
  | By_identity of identity * int
  | Slots of int * int

type deposit =
  | Members of string list
  | Identified of identity list
  | Holding_no_mail

type t =
  | Mart of Mart_plan.t
  | Use_item of { item : string; on : Action_args.member option }
  | Give_bag_item of { item : string; to_ : Action_args.member }
  | Party_swap of swap
  | Mart_sell of Mart_sell.t
  | Buy_coins of Game_corner.purchase
  | Redeem_prize_mon of int
  | Ingame_trade of { offer : string; receive : string option }
  | Spin_for_encounter of { max_batches : int }
  | Cut_tree of Grid_geometry.Direction.t
  | Surf
  | Verify_mail_glitch of Action_args.member
  | Pc_deposit of deposit
  | Pc_withdraw of Pc_withdraw_steps.pick list
  | Pick_up_item of string
  | Read_caught of { at_least : int option }
  | Register_item of string
  | Heal_party of Party_heal.config

let default_spin_batches = 25
let holding_no_mail = "holding_no_mail"
let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

(* Fields are read in the order the decoder that raised read them (a record's
   or a tuple's last first), so args with two bad fields report the same
   one. *)

let identity ~where args =
  let* species = J.string_opt ~where "species" args in
  let* knows = J.list_opt ~where "knows" args in
  let* knows =
    Option.fold ~none:(Ok [])
      ~some:(fun k -> J.strings (where ^ "knows") (`List k))
      knows
  in
  let* slot =
    if J.has "target_slot" args then
      Result.map Option.some (Action_args.slot ~where "target_slot" args)
    else Ok None
  in
  match (slot, species, knows) with
  | None, (None | Some _), [] | None, None, _ ->
      J.error "%starget_slot, or species and knows, is required." where
  | _ -> Ok { species; slot; knows }

let identified ~where args =
  let+ members = J.records ~where "members" args identity in
  Pc_deposit (Identified members)

let pc_deposit ~where args =
  let* member = J.string_opt ~where "member" args in
  let named = List.filter (fun k -> J.has k args) [ "species"; "members" ] in
  match member with
  | _ when List.length named + Option.fold ~none:0 ~some:(fun _ -> 1) member > 1
    ->
      J.error "%sname species, members or member, only one." where
  | None when named = [ "members" ] -> identified ~where args
  | Some m when m = holding_no_mail -> Ok (Pc_deposit Holding_no_mail)
  | Some m -> J.error "%smember is %s, not %s." where m holding_no_mail
  | None ->
      let* species = J.field ~where "species" args in
      let+ species = J.strings (where ^ "species") species in
      Pc_deposit (Members species)

let withdraw_holding ~where args : (Pc_withdraw_steps.holding, _) result =
  match J.find "holding" args with
  | None | Some (`String "nothing") -> Ok Nothing
  | Some (`String "anything") -> Ok Anything
  | Some _ -> J.error "%sholding is \"nothing\" or \"anything\"." where

let pc_withdraw ~where args =
  let* holding = withdraw_holding ~where args in
  let of_species = Pc_withdraw_steps.of_species ~holding in
  match J.find "species" args with
  | None -> Ok (Pc_withdraw [ { Pc_withdraw_steps.any with holding } ])
  | Some (`String s) -> Ok (Pc_withdraw [ of_species s ])
  | Some species -> (
      let* species = J.strings (where ^ "species") species in
      match species with
      | [] -> J.error "%sspecies is empty: name one species or more." where
      | species -> Ok (Pc_withdraw (List.map of_species species)))

let use_item ~options ~where args =
  let* on =
    if J.has "species" args || J.has "role" args || J.has "target_slot" args
    then Result.map Option.some (Action_args.member ~options ~where args)
    else Ok None
  in
  let+ item = J.string ~where "item" args in
  Use_item { item; on }

let give_bag_item ~options ~where args =
  let* to_ = Action_args.member ~options ~where args in
  let+ item = J.string ~where "item" args in
  Give_bag_item { item; to_ }

let swap_knows ~where args =
  let* raw = J.field ~where "knows" args in
  let* moves = J.strings (where ^ "knows") raw in
  if moves = [] then J.error "%sknows is empty: name one move or more." where
  else Ok moves

let party_swap ~options ~where args =
  let slot key = Action_args.slot ~where key args in
  let* species = Action_args.species_opt ~options ~where args in
  if J.has "knows" args then
    let* knows = swap_knows ~where args in
    let+ target = slot "target_slot" in
    Party_swap (By_identity ({ species; slot = None; knows }, target))
  else
    match species with
    | Some species ->
        let+ target = slot "target_slot" in
        Party_swap (By_species (species, target))
    | None ->
        let* b = slot "slot_b" in
        let+ a = slot "slot_a" in
        Party_swap (Slots (a, b))

let ingame_trade ~where args =
  let* receive = J.string_opt ~where "receive" args in
  let+ offer = J.string ~where "species" args in
  Ingame_trade { offer; receive }

let spin ~where args =
  match J.find "max_batches" args with
  | None -> Ok (Spin_for_encounter { max_batches = default_spin_batches })
  | Some _ ->
      let+ max_batches = J.int ~where "max_batches" args in
      Spin_for_encounter { max_batches }

(* At most the National Pokedex's 386. *)
let max_caught = 386

let read_caught ~where args =
  let+ at_least =
    if J.has "at_least" args then
      let* n = J.int ~where "at_least" args in
      if n < 0 || n > max_caught then
        J.error "%sat_least is %d, not 0..%d" where n max_caught
      else Ok (Some n)
    else Ok None
  in
  Read_caught { at_least }

let into make read ~where args = Result.map make (read ~where args)
let no_args request ~where:_ _ = Ok request

let readers ~options stocks =
  [
    ("mart", into (fun p -> Mart p) (Mart_plan.of_args stocks));
    ("use_item", use_item ~options);
    ("give_bag_item", give_bag_item ~options);
    ("party_swap", party_swap ~options);
    ("mart_sell", into (fun s -> Mart_sell s) Mart_sell.of_args);
    ( "buy_coins",
      into
        (fun n -> Buy_coins (Game_corner.apply_options options n))
        Game_corner.coins_of_args );
    ( "redeem_prize_mon",
      into (fun n -> Redeem_prize_mon n) Game_corner.prize_slot_of_args );
    ("ingame_trade", ingame_trade);
    ("spin_for_encounter", spin);
    ( "cut_tree",
      into
        (fun d -> Cut_tree d)
        (fun ~where a -> Grid_maps.Grid_field.direction ~where "direction" a) );
    ("surf", no_args Surf);
    ( "verify_mail_glitch",
      into (fun m -> Verify_mail_glitch m) (Action_args.member ~options) );
    ("pc_deposit", pc_deposit);
    ("pc_withdraw", pc_withdraw);
    ( "pick_up_item",
      into (fun i -> Pick_up_item i) (fun ~where a -> J.string ~where "item" a)
    );
    ("read_caught", read_caught);
    ( "register_item",
      into (fun i -> Register_item i) (fun ~where a -> J.string ~where "item" a)
    );
    ("heal_party", into (fun c -> Heal_party c) Party_heal.of_args);
  ]

let names =
  [
    "mart";
    "use_item";
    "give_bag_item";
    "party_swap";
    "mart_sell";
    "buy_coins";
    "redeem_prize_mon";
    "ingame_trade";
    "spin_for_encounter";
    "cut_tree";
    "surf";
    "verify_mail_glitch";
    "pc_deposit";
    "pc_withdraw";
    "pick_up_item";
    "read_caught";
    "register_item";
    "heal_party";
  ]

let decode ?(options = Run_options.none) stocks name args =
  match List.assoc_opt name (readers ~options stocks) with
  | Some read -> Action_args.decode ~action:name read args
  | None ->
      Error (Pokemon_engine.Failure.cause ~repeats:true "unknown_action" name)

let member_text = Action_args.member_to_string

let line_text (l : Mart_plan.line) =
  Printf.sprintf "%d %s" l.quantity l.line_item

let mart_text (p : Mart_plan.t) =
  let lines = String.concat ", " (List.map line_text p.lines) in
  let budget =
    Option.fold ~none:"" ~some:(Printf.sprintf ", budget $%d") p.budget
  in
  Printf.sprintf "mart %s: %s%s" p.map lines budget

let pick_text (p : Pc_withdraw_steps.pick) =
  Option.value p.species ~default:"any Pokemon"
  ^ match p.holding with Nothing -> "" | Anything -> " (an item or none)"

let deposit_species = function
  | Members species -> species
  | Identified identities ->
      List.filter_map (fun (i : identity) -> i.species) identities
  | Holding_no_mail -> []

let deposit_count = function
  | Members l -> List.length l
  | Identified l -> List.length l
  | Holding_no_mail -> 1

let identity_text { species; slot; knows } =
  String.concat " "
    (Option.to_list species
    @ Option.fold ~none:[]
        ~some:(fun s -> [ Printf.sprintf "(slot %d)" s ])
        slot
    @ if knows = [] then [] else [ "knowing " ^ String.concat ", " knows ])

let to_string = function
  | Mart p -> mart_text p
  | Use_item { item; on } ->
      "use " ^ item
      ^ Option.fold ~none:"" ~some:(fun m -> " on " ^ member_text m) on
  | Give_bag_item { item; to_ } -> "give " ^ item ^ " to " ^ member_text to_
  | Party_swap (By_species (s, n)) -> Printf.sprintf "swap %s to slot %d" s n
  | Party_swap (By_identity (id, n)) ->
      Printf.sprintf "swap %s to slot %d" (identity_text id) n
  | Party_swap (Slots (a, b)) -> Printf.sprintf "swap slots %d and %d" a b
  | Mart_sell s -> Mart_sell.describe s
  | Buy_coins p -> Game_corner.describe p
  | Redeem_prize_mon n -> Printf.sprintf "redeem prize row %d" n
  | Ingame_trade { offer; receive } ->
      "trade " ^ offer ^ Option.fold ~none:"" ~some:(( ^ ) " for ") receive
  | Spin_for_encounter { max_batches } ->
      Printf.sprintf "spin for an encounter, %d batches at most" max_batches
  | Cut_tree d -> "cut the tree to the " ^ Grid_geometry.Direction.name d
  | Surf -> "surf onto water"
  | Verify_mail_glitch m -> "verify the mail glitch on " ^ member_text m
  | Pc_deposit (Members l) -> "deposit " ^ String.concat ", " l ^ " at the PC"
  | Pc_deposit Holding_no_mail -> "deposit the member holding no Mail at the PC"
  | Pc_deposit (Identified l) ->
      "deposit " ^ String.concat ", " (List.map identity_text l) ^ " at the PC"
  | Pc_withdraw [ { species = None; holding = Nothing } ] ->
      "withdraw the first Pokemon in the box at the PC"
  | Pc_withdraw [ { species = Some s; holding = Nothing } ] ->
      "withdraw the first " ^ s ^ " in the box at the PC"
  | Pc_withdraw picks ->
      "withdraw "
      ^ String.concat ", " (List.map pick_text picks)
      ^ " from the box at the PC"
  | Pick_up_item item -> "pick up " ^ item
  | Read_caught { at_least } ->
      "read the species caught"
      ^ Option.fold ~none:"" ~some:(Printf.sprintf ", at least %d") at_least
  | Register_item item -> "register " ^ item ^ " on SELECT"
  | Heal_party cfg -> (
      match cfg.hp_item with
      | Some hp -> Printf.sprintf "heal party (%s, %s)" cfg.status_item hp
      | None -> Printf.sprintf "heal party (%s)" cfg.status_item)
