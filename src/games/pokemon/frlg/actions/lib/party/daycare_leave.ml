open Frlg_readers
module J = Json_field
module M = Menu_input
module Failure = Pokemon_engine.Failure

let name = "daycare_leave"
let max_members = 2
let ( let* ) = Result.bind
let party_timeout_ms = 15000
let party_press_ms = 1500
let store_menu_ms = 1000
let store_hold_ms = 100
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

let await_party what =
  ignore
    (M.await_screen ~timeout_ms:party_timeout_ms ~code:"daycare_no_party" what
       Party_menu.party_menu)

(* From the party: the member's slot, A, then A on STORE, the submenu's
   first row. *)
let store ~log slot species =
  log (Printf.sprintf "Day Care: leave %s (slot %d)." species slot);
  Party_actions.choose_slot slot;
  ignore
    (Effects.submit
       [
         Wire.press ~hold_ms:store_hold_ms ~cooldown_ms:store_menu_ms [ Wire.A ];
       ]
      : Wire.batch_done)

(* After a store: A through her lines to the second offer's party. *)
let to_next_party () =
  M.press_until ~max_presses:max_offer_presses ~code:"daycare_no_second_offer"
    "the party for the second member" Wire.A ~cooldown_ms:party_press_ms
    Party_menu.party_menu;
  await_party "the party for the second member"

let read_party ~log =
  Party_summary.read ~log
    ~read_level:(fun _ -> false)
    ~read_moves:(fun _ -> false)
    ()
  |> List.map (fun (m : Room_policy.member) -> m.species)

(* Her offer taken: A and YES, then A to the party. *)
let open_party () =
  M.press Wire.A;
  M.answer_yes ~code:"daycare_no_question" ~taken:Party_menu.party_menu
    "the Day Care lady's offer";
  M.press_until ~max_presses:max_offer_presses ~code:"daycare_no_party"
    "the party to leave from" Wire.A ~cooldown_ms:party_press_ms
    Party_menu.party_menu;
  await_party "the party to leave from"

let store_each ~log ~party picks =
  let n = List.length picks in
  List.iteri
    (fun i (slot, s) ->
      store ~log slot s;
      party := Party_roster.remove !party s;
      if i < n - 1 then to_next_party ())
    picks

let leave ~log ~party species () =
  let names = read_party ~log in
  party := Party_roster.of_list names;
  match pick_slots names species with
  | Error e -> M.fail "daycare_no_member" e
  | Ok slots ->
      open_party ();
      store_each ~log ~party (List.combine slots species);
      M.settle_back ~label:"Day Care" ~log

let run ~log ~party (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok species -> M.run (leave ~log ~party species)

let handlers ~log ~party = [ (name, run ~log ~party) ]
