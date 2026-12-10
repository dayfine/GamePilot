module A = Frlg_actions

(* After a read that failed in a menu: B through it back to the overworld, so
   the next read starts there. *)
let back_to_overworld ~log =
  match
    A.Menu_input.run (fun () ->
        A.Menu_input.settle_back ~label:"postcondition read failed" ~log)
  with
  | Ok () -> ()
  | Error cause ->
      log
        ("[Postcondition] not back: "
        ^ Pokemon_engine.Failure.cause_to_string cause)

(* One read in the menu actions' probes; [None] when it failed, but [absent]
   when it failed for want of the item it reads. *)
let read ?absent ~log what body =
  let value = ref None in
  match A.Menu_input.run (fun () -> value := body ()) with
  | Ok () -> !value
  | Error { code = "not_in_bag"; _ } when absent <> None ->
      log (Printf.sprintf "[Postcondition] %s: not in the bag" what);
      back_to_overworld ~log;
      absent
  | Error cause ->
      log
        (Printf.sprintf "[Postcondition] %s not read: %s" what
           (Pokemon_engine.Failure.cause_to_string cause));
      back_to_overworld ~log;
      None

let level_species (promised : Pokemon_engine.Postconditions.t) =
  List.map
    (fun (l : Pokemon_engine.Postconditions.level) -> l.species)
    promised.levels

let moves_species (promised : Pokemon_engine.Postconditions.t) =
  List.map
    (fun (k : Pokemon_engine.Postconditions.knows) -> k.species)
    promised.knows

(* The party as read for the end checks: in one pass over the summaries
   (Party_summary), each member's species, its level when a level is promised
   for its species and its moves when moves are; [None] when nothing of the
   party is promised or the pass failed. *)
let party_pass ~log (promised : Pokemon_engine.Postconditions.t) =
  let levels = level_species promised and moves = moves_species promised in
  let pass () =
    Some
      (A.Party_summary.read ~log
         ~read_level:(fun s -> List.mem s levels)
         ~read_moves:(fun s -> List.mem s moves)
         ())
  in
  if promised.party = None && levels = [] && moves = [] then None
  else read ~log "party" pass

let species_of (m : Room_policy.member) =
  if m.species = A.Party_summary.unread_species then None else Some m.species

(* A member's [part] as read, paired with its species; [None], logged, when it
   did not read. *)
let member_part ~log what part species (m : Room_policy.member) =
  let value = part m in
  if value = None then
    log
      (Printf.sprintf "[Postcondition] %s of %s (slot %d) not read" what species
         m.slot);
  Option.map (fun v -> (species, v)) value

(* A promised species' [part] of every member of it in the party as read. *)
let of_species ~log what part members species =
  let same (m : Room_policy.member) = m.species = species in
  match List.filter same members with
  | [] ->
      log ("[Postcondition] " ^ species ^ " not in the party as read");
      []
  | members_of_species ->
      List.filter_map (member_part ~log what part species) members_of_species

(* Each promised species' [part] of every member of that species in the party
   as read, so a promise of a species the party holds twice is checked on both
   (Postcondition_check passes it on either); a member whose part did not read
   is left out. *)
let per_member ~log members what part species =
  match members with
  | None -> []
  | Some members -> List.concat_map (of_species ~log what part members) species

let item_count ~log ({ bag_item; _ } : Pokemon_engine.Postconditions.bag_count)
    =
  Option.map
    (fun count -> (bag_item, count))
    (read ~log ("item " ^ bag_item) (fun () -> A.Bag_items.count ~log bag_item))

let party_marks ~log () =
  Some
    (List.map A.Mail_glitch_use.name_of_mark
       (A.Mail_glitch_use.read_marks ~log))

let observe ~log (promised : Pokemon_engine.Postconditions.t) :
    Pokemon_engine.Postcondition_check.observed =
  let when_promised promised what body =
    if promised then read ~log what body else None
  in
  (* In this order: a record's fields are evaluated in no set order. *)
  let members = party_pass ~log promised in
  let party =
    if promised.party = None then None
    else Option.map (List.map species_of) members
  in
  let coins =
    when_promised (promised.coins <> None) "coins" (fun () ->
        A.Coin_case.read ~log)
  in
  let caught =
    when_promised (promised.caught <> None) "caught" (fun () ->
        A.Trainer_card_caught.read ~log)
  in
  let money =
    when_promised (promised.money <> None) "money" (fun () ->
        A.Trainer_card_money.read ~log)
  in
  let items = List.filter_map (item_count ~log) promised.items in
  let knows =
    per_member ~log members "moves" (fun m -> m.moves) (moves_species promised)
  in
  let levels =
    per_member ~log members "level" (fun m -> m.level) (level_species promised)
  in
  let marks =
    when_promised (promised.marks <> None) "marks" (party_marks ~log)
  in
  {
    Pokemon_engine.Postcondition_check.nothing_read with
    party;
    items;
    coins;
    caught;
    money;
    knows;
    levels;
    marks;
  }

let gained : Engine_postcondition.Count.t -> bool = function
  | Engine_postcondition.Count.Gained _ -> true
  | Engine_postcondition.Count.Exactly _ | Engine_postcondition.Count.At_least _
    ->
      false

let at_start ~log (promised : Pokemon_engine.Postconditions.t) =
  let spent =
    match promised.money with
    | Some (Engine_postcondition.Money.Spent _) -> true
    | _ -> false
  and coins = Option.fold ~none:false ~some:gained promised.coins
  and caught = Option.fold ~none:false ~some:gained promised.caught
  and items =
    List.filter
      (fun (b : Pokemon_engine.Postconditions.bag_count) -> gained b.count)
      promised.items
  in
  if spent || coins || caught || items <> [] then
    log "[Postcondition] at the start, for what the checkpoint changes:";
  let start_money =
    if spent then
      read ~log "money at the start" (fun () -> A.Trainer_card_money.read ~log)
    else None
  in
  let start_coins =
    (* No Coin Case yet: no coins. *)
    if coins then
      read ~absent:0 ~log "coins at the start" (fun () -> A.Coin_case.read ~log)
    else None
  in
  let start_caught =
    if caught then
      read ~log "caught at the start" (fun () ->
          A.Trainer_card_caught.read ~log)
    else None
  in
  let start_items = List.filter_map (item_count ~log) items in
  {
    Pokemon_engine.Postcondition_check.start_money;
    start_coins;
    start_caught;
    start_items;
  }

let party_summary ~log =
  read ~log "party summary" (fun () -> Some (A.Party_summary.read_all ~log ()))

let party_after ~log ~known =
  read ~log "party after the kept members" (fun () ->
      Some (A.Party_summary.read_after ~log ~known ()))

let party_unless_unchanged ~log ~kept =
  read ~log "party, unless unchanged" (fun () ->
      Some (A.Party_summary.read_unless_unchanged ~log ~kept ()))

let trainer_card ~log =
  read ~log "Trainer Card badges" (fun () -> A.Trainer_card_badges.read ~log)
