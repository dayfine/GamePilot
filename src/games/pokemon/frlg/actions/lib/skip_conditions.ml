let pokedex_seen = Skip_condition_syntax.pokedex_seen
let pokedex_not_seen = Skip_condition_syntax.pokedex_not_seen
let pokedex_caught = Skip_condition_syntax.pokedex_caught
let party_slot_holds_mail = Skip_condition_syntax.party_slot_holds_mail
let party_has_species = Skip_condition_syntax.party_has_species
let bag_has_item = Skip_condition_syntax.bag_has_item
let coins_at_least = Skip_condition_syntax.coins_at_least
let on_map = Skip_condition_syntax.on_map
let route12_snorlax_gone = Skip_condition_syntax.route12_snorlax_gone
let option_holds = Skip_condition_syntax.option_holds
let on_map_arg = Skip_condition_syntax.on_map_arg
let check_on_map = Skip_condition_syntax.check_on_map
let reads_pokedex = Skip_condition_syntax.reads_pokedex
let reads_species = Skip_condition_syntax.reads_species
let check_syntax = Skip_condition_syntax.check_syntax
let check = Skip_condition_syntax.check

type pokedex_want = Skip_condition_syntax.pokedex_want =
  | Seen
  | Not_seen
  | Caught

let not_read cause =
  ( "not read ("
    ^ Pokemon_engine.Failure.cause_to_string cause
    ^ "), so not skipped",
    false )

let unread = ("not read, so not skipped", false)

let holds_for want (e : Pokedex_entry.entry) =
  match (want, e) with
  | Seen, (Seen | Caught) | Not_seen, Not_seen | Caught, Caught -> true
  | _ -> false

let answer ~want = function
  | Ok e -> (Pokedex_entry.entry_name e, holds_for want e)
  | Error cause -> not_read cause

(* The first species that does not hold answers for all of them; the last one
   when all hold. *)
let rec answer_all ~want ~entry = function
  | [] -> unread
  | species :: rest -> (
      let what, holds = answer ~want (entry species) in
      match rest with
      | _ :: _ when holds -> answer_all ~want ~entry rest
      | _ -> (species ^ " " ^ what, holds))

let mail_answer ~slot = function
  | Error cause -> not_read cause
  | Ok marks -> (
      match List.nth_opt marks (slot - 1) with
      | Some Frlg_readers.Party_menu.Mail -> ("mail", true)
      | Some mark -> (Frlg_readers.Party_menu.mark_name mark, false)
      | None -> ("empty", false))

let species_answer ~species = function
  | Error cause -> not_read cause
  | Ok members ->
      if List.mem (Some species) members then ("in party", true)
      else ("not in party", false)

let bag_answer ~min_qty = function
  | Error cause -> not_read cause
  | Ok None -> unread
  | Ok (Some n) -> (Printf.sprintf "%d (need %d)" n min_qty, n >= min_qty)

let coins_answer ~min = function
  | Error cause -> not_read cause
  | Ok None -> unread
  | Ok (Some n) -> (Printf.sprintf "%d coins (need %d)" n min, n >= min)

let back_to_overworld ~log =
  ignore
    (Menu_input.run (fun () ->
         Menu_input.settle_back ~label:"skip read failed" ~log))

let run_read ~log body =
  let value = ref None in
  match Menu_input.run (fun () -> value := Some (body ())) with
  | Ok () -> Ok (Option.get !value)
  | Error cause ->
      back_to_overworld ~log;
      Error cause

let read_party_marks ~log () =
  run_read ~log (fun () -> Mail_glitch_use.read_marks ~log)

let read_party_species ~log () =
  run_read ~log (fun () -> Party_species.read_all ~log)

let read_bag_count ~log slug =
  if Berry_pouch.is_berry slug then
    match run_read ~log (fun () -> Berry_pouch.count ~log slug) with
    | Error { code = "not_in_bag"; _ } -> Ok (Some 0)
    | other -> other
  else run_read ~log (fun () -> Bag_items.count ~log slug)

let read_coins ~log () =
  match run_read ~log (fun () -> Coin_case.read ~log) with
  | Error { code = "not_in_bag"; _ } -> Ok (Some 0)
  | other -> other

let read_bridge () =
  match Frlg_readers.Route12_bridge.read () with
  | Clear -> ("bridge clear", true)
  | Unconfirmed -> ("bridge not confirmed clear", false)
  | Unread -> unread

type readers = {
  entry : string -> (Pokedex_entry.entry, Pokemon_engine.Failure.cause) result;
  marks :
    unit ->
    (Frlg_readers.Party_menu.mark list, Pokemon_engine.Failure.cause) result;
  party : unit -> (string option list, Pokemon_engine.Failure.cause) result;
  bag : string -> (int option, Pokemon_engine.Failure.cause) result;
  coins : unit -> (int option, Pokemon_engine.Failure.cause) result;
  bridge : unit -> string * bool;
}

let evaluate readers = function
  | Skip_condition_syntax.Pokedex p ->
      Some (answer_all ~want:p.want ~entry:readers.entry p.species)
  | Party_mail slot -> Some (mail_answer ~slot (readers.marks ()))
  | Party_species species -> Some (species_answer ~species (readers.party ()))
  | Bag_item { slug; min_qty } -> Some (bag_answer ~min_qty (readers.bag slug))
  | Coins min -> Some (coins_answer ~min (readers.coins ()))
  | Route12_snorlax_gone -> Some (readers.bridge ())
  | Other -> None

let condition_holds ~log readers condition =
  let answer =
    Option.bind
      (Result.to_option (Skip_condition_syntax.parse condition))
      (evaluate readers)
  in
  match answer with
  | None -> false
  | Some (what, holds) ->
      log (Printf.sprintf "[Skip] %s: %s." condition what);
      holds

let holds ~log =
  condition_holds ~log
    {
      entry = Pokedex_entry_steps.read ~log;
      marks = read_party_marks ~log;
      party = read_party_species ~log;
      bag = read_bag_count ~log;
      coins = read_coins ~log;
      bridge = read_bridge;
    }

let remembered read =
  let answers = Hashtbl.create 4 in
  fun condition ->
    match Hashtbl.find_opt answers condition with
    | Some holds -> holds
    | None ->
        let holds = read condition in
        Hashtbl.replace answers condition holds;
        holds

let read_once ~log =
  let marks = remembered (fun _ -> read_party_marks ~log ()) in
  let party = remembered (fun _ -> read_party_species ~log ()) in
  let coins = remembered (fun _ -> read_coins ~log ()) in
  let bridge = remembered (fun () -> read_bridge ()) in
  condition_holds ~log
    {
      entry = remembered (Pokedex_entry_steps.read ~log);
      marks = (fun () -> marks "party_marks");
      party = (fun () -> party "party_species");
      bag = remembered (read_bag_count ~log);
      coins = (fun () -> coins "coins");
      bridge;
    }
