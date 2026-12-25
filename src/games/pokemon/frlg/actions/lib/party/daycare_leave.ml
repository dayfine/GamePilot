open Frlg_readers
module J = Json_field
module M = Menu_input
module C = Menu_cursor
module Failure = Pokemon_engine.Failure

let name = "daycare_leave"
let max_members = 2
let ( let* ) = Result.bind
let party_timeout_ms = 15000
let party_press_ms = 1500
let store_row = 0
let max_offer_presses = 8

(* The first index of [x] in [l], from 0. *)
let index_of x l =
  let rec go i = function
    | [] -> None
    | y :: rest -> if y = x then Some i else go (i + 1) rest
  in
  go 0 l

let rec drop_nth i = function
  | [] -> []
  | x :: rest -> if i = 0 then rest else x :: drop_nth (i - 1) rest

let pick_slots party species =
  if List.length species > max_members then
    Error (Printf.sprintf "the Day Care raises %d, not more" max_members)
  else
    let rec go party acc = function
      | [] -> Ok (List.rev acc)
      | s :: rest -> (
          match index_of s party with
          | None -> Error (s ^ " is not in the party")
          | Some i -> go (drop_nth i party) ((i + 1) :: acc) rest)
    in
    go party [] species

let decode args =
  let where = "daycare_leave." in
  let* raw = J.field ~where "species" args in
  let* species =
    match raw with
    | `String s -> Ok [ s ]
    | json -> J.strings (where ^ "species") json
  in
  match List.length species with
  | 1 | 2 -> Ok (List.map String.lowercase_ascii species)
  | n -> Error (Printf.sprintf "%sspecies names %d, not 1 or 2" where n)

let ditto_there_key = "ditto_there"

let ditto_there args =
  J.bool_or ~where:"daycare_leave." ~default:false ditto_there_key args

type game_steps = {
  read_party : unit -> string list;
  open_party : unit -> unit;
  store : slot:int -> string -> unit;
  to_next_party : unit -> unit;
  settle : unit -> unit;
}

let rec remove_first x = function
  | [] -> []
  | y :: rest -> if y = x then rest else y :: remove_first x rest

let party_after party species =
  List.fold_left (Fun.flip remove_first) party species

let check_left ~before ~after species =
  let expected = party_after before species in
  if after = expected then Ok ()
  else
    Error
      (Printf.sprintf
         "the party reads %s after the Day Care, not %s: %s not left"
         (String.concat ", " after)
         (String.concat ", " expected)
         (String.concat ", " species))

let store_each steps picks =
  let n = List.length picks in
  List.iteri
    (fun i (slot, s) ->
      steps.store ~slot s;
      if i < n - 1 then steps.to_next_party ())
    picks

let picks ~ditto_there before species =
  if ditto_there && List.mem "ditto" before then
    Error
      (Failure.cause ~repeats:true "daycare_ditto_in_party"
         "a Ditto is in the party; pass ditto=party, or box a spare one")
  else
    Result.map_error
      (Failure.cause "daycare_no_member")
      (pick_slots before species)

let leave ~ditto_there steps species =
  let before = steps.read_party () in
  match picks ~ditto_there before species with
  | Error cause -> Error cause
  | Ok slots -> (
      steps.open_party ();
      store_each steps (List.combine slots species);
      steps.settle ();
      let after = steps.read_party () in
      match check_left ~before ~after species with
      | Ok () -> Ok after
      | Error e -> Error (Failure.cause "daycare_not_left" e))

let await_party what =
  ignore
    (M.await_screen ~timeout_ms:party_timeout_ms ~code:"daycare_no_party" what
       Party_menu.party_menu)

(* STORE taken: the member's menu and the party gone for her lines. *)
let stored m =
  (not (Party_actions.member_menu m)) && not (Party_menu.party_menu m)

(* From the party: the member's slot until its menu (STORE, SUMMARY, CANCEL)
   shows, then STORE until the party closes. The menu ignores an A pressed
   while it opens, so each A waits for the screen before it. *)
let store ~log ~slot species =
  log (Printf.sprintf "Day Care: leave %s (slot %d)." species slot);
  Party_actions.on_member_menu slot (fun () ->
      C.choose ~code:"daycare_not_stored" C.member_menu store_row ~taken:stored)

(* After a store: A through her lines to the second offer's party. *)
let to_next_party () =
  M.press_until ~max_presses:max_offer_presses ~code:"daycare_no_second_offer"
    "the party for the second member" Wire.A ~cooldown_ms:party_press_ms
    Party_menu.party_menu;
  await_party "the party for the second member"

let read_party ~log () =
  Party_summary.read ~log
    ~read_level:(fun _ -> false)
    ~read_moves:(fun _ -> false)
    ()
  |> List.map (fun (m : Room_policy.member) -> m.species)

(* Her offer taken: A and YES, then A to the party. *)
let open_party () =
  M.start_talk ~code:"daycare_no_talk" "the Day Care lady's talk";
  M.answer_yes ~code:"daycare_no_question" ~taken:Party_menu.party_menu
    "the Day Care lady's offer";
  M.press_until ~max_presses:max_offer_presses ~code:"daycare_no_party"
    "the party to leave from" Wire.A ~cooldown_ms:party_press_ms
    Party_menu.party_menu;
  await_party "the party to leave from"

let live_game_steps ~log =
  {
    read_party = read_party ~log;
    open_party;
    store = store ~log;
    to_next_party;
    settle = (fun () -> M.settle_back ~label:"Day Care" ~log);
  }

let leave_live ~log ~party ~ditto_there species () =
  match leave ~ditto_there (live_game_steps ~log) species with
  | Ok after ->
      party := Party_roster.of_list after;
      log ("Day Care: party now " ^ String.concat ", " after ^ ".")
  | Error cause -> M.raise_error (Error cause)

let run ~log ~party (_ : Pokemon_engine.Plan.event) args =
  let decoded =
    let* species = decode args in
    let* ditto_there = ditto_there args in
    Ok (species, ditto_there)
  in
  match decoded with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok (species, ditto_there) ->
      M.run (leave_live ~log ~party ~ditto_there species)

let handlers ~log ~party = [ (name, run ~log ~party) ]
