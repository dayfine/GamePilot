module P = Pokemon_engine.Plan
module Postconditions = Pokemon_engine.Postconditions
module A = Frlg_actions

type need = {
  joins : (string * string) list;
  used : string list;
  moves : string list;
  free : int;
}

let party_size = 6
let field_moves = [ "cut"; "fly"; "surf"; "strength"; "waterfall" ]
let field_move_users = A.Action_args.field_move_users

type event_effect = {
  eff_joined : string list;
  eff_used : string list;
  eff_freed : int;
  eff_traded : string option;
  eff_moves : string list;
}

let no_effect =
  {
    eff_joined = [];
    eff_used = [];
    eff_freed = 0;
    eff_traded = None;
    eff_moves = [];
  }

let member_species = function
  | A.Action_args.Species s -> [ s ]
  | A.Action_args.Slot _ -> []

let of_request : A.Action_requests.t -> event_effect = function
  | Redeem_prize_mon slot ->
      {
        no_effect with
        eff_joined =
          Option.to_list (List.nth_opt A.Game_corner.fire_red_prizes slot);
      }
  | Pc_deposit (d, _) ->
      {
        no_effect with
        eff_used = A.Action_requests.deposit_species d;
        eff_freed = A.Action_requests.deposit_count d;
      }
  | Ingame_trade { offer; receive } ->
      { no_effect with eff_used = [ offer ]; eff_traded = receive }
  | Use_item { on = Some m; _ } ->
      { no_effect with eff_used = member_species m }
  | Give_bag_item { to_; _ } -> { no_effect with eff_used = member_species to_ }
  | Party_swap (By_species (s, _))
  | Party_swap (By_identity ({ species = Some s; _ }, _)) ->
      { no_effect with eff_used = [ s ] }
  | Party_swap (By_identity ({ species = None; _ }, _)) -> no_effect
  | Verify_mail_glitch m -> { no_effect with eff_used = member_species m }
  | Pc_withdraw { picks; _ } ->
      { no_effect with eff_joined = A.Pc_withdraw_steps.named picks }
  | Cut_tree _ -> { no_effect with eff_moves = [ "cut" ] }
  | Surf -> { no_effect with eff_moves = [ "surf" ] }
  | Mart _ | Mart_sell _
  | Use_item { on = None; _ }
  | Party_swap (Slots _)
  | Buy_coins _ | Spin_for_encounter _ | Pick_up_item _ | Read_caught _
  | Register_item _ | Heal_party _ | Wait_free_control ->
      no_effect

(* Collecting uncaught species needs no room: a full party sends them to the
   PC. *)
let of_capture ~single (plan : A.Capture_plan.t) =
  let eff_joined =
    match plan.target with
    | Species s -> List.init (if single then 1 else plan.catches) (fun _ -> s)
    | Uncaught _ -> []
  in
  { no_effect with eff_joined }

(* A [static_rng] that parks on a shiny (flees it so the save keeps it) adds
   no lasting member: its calibration catches are undone by the next reset.
   It still needs a free slot while it runs: a join that leaves again. *)
let parks_shiny args =
  Result.value ~default:false
    (Json_field.bool_or ~where:"" ~default:false "park_on_shiny" args)

let parked plan =
  let caught = of_capture ~single:true plan in
  { caught with eff_freed = List.length caught.eff_joined }

(* One RNG catch: parked when the args say so. *)
let of_rng args plan =
  if parks_shiny args then parked plan else of_capture ~single:true plan

let decode_error ~where (cause : Pokemon_engine.Failure.cause) =
  where ^ cause.detail

(* A roamer catch's catcher stays: it leads the catch. A bank catches
   nothing: no one joins. *)
let of_roamer_catch (p : A.Roamer_catch_plan.t) =
  match p.mode with
  | Bank | Chip -> { no_effect with eff_used = [ p.catcher ] }
  | Catch ->
      { (of_capture ~single:true p.capture) with eff_used = [ p.catcher ] }

let action_effect ~where action args =
  let map f r = Result.map f (Result.map_error (decode_error ~where) r) in
  if action = "mart" then Ok no_effect
  else if List.mem action A.Action_requests.names then
    map of_request (A.Action_requests.decode A.Mart_plan.empty action args)
  else
    match (action, List.assoc_opt action field_move_users) with
    | _, Some move -> Ok { no_effect with eff_moves = [ move ] }
    | "capture", _ ->
        map (of_capture ~single:false) (A.Capture_plan.decode args)
    | "wild_rng", _ | "static_rng", _ ->
        map (of_rng args) (A.Capture_plan.decode_hunt ~action args)
    | "roamer_catch", _ -> map of_roamer_catch (A.Roamer_catch_plan.decode args)
    (* Its species is the gift's, read for the fossil: no member used. *)
    | "revive_fossil", _ -> Ok no_effect
    (* A gift, or a member taken back from the Day Care, joins the party. *)
    | "gift_rng", _ | "daycare_take", _ ->
        let decode ~where a = Json_field.string ~where "species" a in
        map
          (fun s -> { no_effect with eff_joined = [ s ] })
          (A.Action_args.decode ~action decode args)
    | _ ->
        map
          (fun eff_used -> { no_effect with eff_used })
          (A.Action_args.decode ~action A.Action_args.named_species args)

type scan = {
  scan_joins : (string * string) list;
  scan_used : string list;
  scan_traded : string list;
  scan_moves : string list;
  delta : int;
  peak : int;
  skipped_joins : string list list;
      (** The [skip_if] of each join that may be skipped and is not yet paired
          with a deposit skipped on the same conditions. *)
}

let empty_scan =
  {
    scan_joins = [];
    scan_used = [];
    scan_traded = [];
    scan_moves = [];
    delta = 0;
    peak = 0;
    skipped_joins = [];
  }

(* Drops up to [n] joins skipped on [skip]; how many it dropped. *)
let pair_skipped skip n pending =
  let rec go n kept = function
    | c :: rest when n > 0 && c = skip -> go (n - 1) kept rest
    | c :: rest -> go n (c :: kept) rest
    | [] -> (n, List.rev kept)
  in
  let left, pending = go n [] pending in
  (n - left, pending)

let not_brought acc s =
  not (List.mem_assoc s acc.scan_joins || List.mem s acc.scan_traded)

(* A [pc_deposit] frees party slots: 1 for a role deposit ("member":
   "holding_no_mail"), or one per species in ["species"]. An unconditional
   one always does; one with a [skip_if] only as many as the joins skipped on
   the same conditions before it (a withdraw, evolve and store that all skip
   once the Pokédex has the evolution run or skip together). *)
let apply_effect id ~skip acc eff =
  let freed, pending =
    match skip with
    | [] -> (eff.eff_freed, acc.skipped_joins)
    | _ -> pair_skipped skip eff.eff_freed acc.skipped_joins
  in
  let joined = List.length eff.eff_joined in
  let pending =
    if skip = [] then pending else pending @ List.init joined (fun _ -> skip)
  in
  (* An event that both joins and frees (a parked hunt) needs the slot first. *)
  let delta = acc.delta + joined - freed in
  let peak = max acc.peak (max delta (acc.delta + joined)) in
  {
    scan_joins = acc.scan_joins @ List.map (fun s -> (s, id)) eff.eff_joined;
    scan_used = acc.scan_used @ List.filter (not_brought acc) eff.eff_used;
    scan_traded = Option.to_list eff.eff_traded @ acc.scan_traded;
    scan_moves = eff.eff_moves @ acc.scan_moves;
    delta;
    peak;
    skipped_joins = pending;
  }

let rec event id acc (e : P.event) =
  match (e.kind, e.way) with
  | Named_action args, Some action ->
      let where = id ^ " " ^ e.id ^ ": " in
      Result.map
        (apply_effect id ~skip:e.skip_if acc)
        (action_effect ~where action args)
  | Branch { then_; else_; _ }, _ ->
      List.fold_left
        (fun acc sub -> Result.bind acc (fun acc -> event id acc sub))
        (Ok acc) (then_ @ else_)
  | _ -> Ok acc

let promised (p : Postconditions.t) =
  match p.party with
  | Some (Postconditions.Party_in_order l) -> l
  | Some (Postconditions.Party_includes { members; slots }) ->
      members @ List.map (fun (s : Postconditions.slot) -> s.species) slots
  | None -> []

let plan acc (p : P.t) =
  let id = p.checkpoint.checkpoint_id in
  let step acc e = Result.bind acc (fun acc -> event id acc e) in
  let events =
    P.resolve_branches
      ~flag_holds:(A.Skip_conditions.option_holds Run_options.none)
      p.checkpoint.events
  in
  let add_promised acc =
    let extra = promised (Postconditions.stated p.postconditions) in
    { acc with scan_used = acc.scan_used @ List.filter (not_brought acc) extra }
  in
  Result.map add_promised (List.fold_left step (Ok acc) events)

let chain_need plans =
  let step acc p = Result.bind acc (fun acc -> plan acc p) in
  Result.map
    (fun acc ->
      {
        joins = acc.scan_joins;
        used = List.sort_uniq compare acc.scan_used;
        moves = List.sort_uniq compare acc.scan_moves;
        free = acc.peak;
      })
    (List.fold_left step (Ok empty_scan) plans)

let free_needed need = need.free

type member = Room_policy.member

let lead_stays = true

let rules need : Room_policy.rules =
  {
    party_size;
    used = need.used;
    field_moves;
    needed_moves = need.moves;
    lead_stays;
  }

let precondition need : Room_policy.precondition =
  { free_slots = free_needed need }

let deposits need party =
  Result.map
    (List.map (fun (d : Room_policy.deposit) -> d.species))
    (Room_policy.choose (rules need) (precondition need) party)

let unread slot species : member =
  {
    slot = slot + 1;
    species = Option.value species ~default:"?";
    level = None;
    moves = None;
  }

let joins_text need =
  String.concat ", " (List.map (fun (s, id) -> s ^ " " ^ id) need.joins)

let party_read need members =
  let free = Printf.sprintf "%d free" (party_size - List.length members) in
  match deposits need members with
  | Ok [] -> (free, Some true)
  | Ok l -> (free ^ "; deposit " ^ String.concat ", " l, Some false)
  | Error why -> (free ^ "; " ^ why, Some false)

let report need ~members party =
  let text =
    Printf.sprintf "%d free party slots (%s)" (free_needed need)
      (joins_text need)
  in
  match (members, party) with
  | Some members, _ ->
      let read, ok = party_read need members in
      (text, read, ok)
  | None, Some party ->
      let read, ok = party_read need (List.mapi unread party) in
      (text, read, ok)
  | None, None -> (text, "party not read", None)
