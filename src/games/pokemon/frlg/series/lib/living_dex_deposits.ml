module D = Frlg_checkpoints.Box_deposits
module F = Living_dex_file
module T = Frlg_actions.Deposit_target

let ( let* ) = Result.bind

type placed =
  | Into of Frlg_actions.Living_dex_plan.slot
  | Outside
  | Unknown of string

let row_at (t : F.t) (slot : Frlg_actions.Living_dex_plan.slot) =
  List.find_opt (fun (r : F.row) -> r.box = slot.box && r.pos = slot.pos) t.rows

(* What a slot holds once [held] was stored in it. *)
let stored_row ~trades (r : F.row) held shiny : F.row =
  let there = Some held in
  let waits = F.waits trades r.species there shiny in
  let status : F.status =
    if held = r.species && shiny <> Some false then Filled
    else if waits <> None then Waiting
    else Other
  in
  { r with there; shiny; waits; status }

let fill ?(trades = []) (slot : Frlg_actions.Living_dex_plan.slot) ~species
    ~shiny (t : F.t) =
  let rows =
    List.map
      (fun (r : F.row) ->
        if r.box = slot.box && r.pos = slot.pos then
          stored_row ~trades r species shiny
        else r)
      t.rows
  in
  { t with rows }

let empty_in t (c : T.choice) =
  match row_at t c.slot with Some r -> r.there = None | None -> false

let first_free t (d : D.deposit) choices =
  if t.F.stale_since <> None then
    Unknown (d.species ^ ": which of its slots was free (the file is stale)")
  else
    match List.find_opt (empty_in t) choices with
    | Some c -> Into c.slot
    | None -> Outside

let place names evolutions t (d : D.deposit) =
  match T.choices names evolutions d.species d.target with
  | Error cause -> Unknown (d.species ^ ": " ^ cause.detail)
  | Ok [] -> Unknown (d.species ^ ": no slot")
  | Ok (c :: _ as choices) -> (
      match d.target with
      | T.Living_dex_if_free -> first_free t d choices
      | T.Living_dex | T.Slot _ -> Into c.slot)

let apply ?trades names evolutions deposits t =
  List.fold_left
    (fun (t, unknown) (d : D.deposit) ->
      match place names evolutions t d with
      | Into slot ->
          (fill ?trades slot ~species:d.species ~shiny:d.shiny t, unknown)
      | Outside -> (t, unknown)
      | Unknown why -> (t, unknown @ [ why ]))
    (t, []) deposits

(* What the file cannot follow besides the deposits: a withdrawal (which slot
   it left) and a Day Care move (whether a shiny went or came back). *)
let unfollowed (changes : D.changes) moves =
  let daycare = function
    | D.Leaves _ | D.Takes _ -> true
    | D.Swaps _ | D.Swaps_to _ -> false
  in
  (if changes.withdrawals = [] then [] else [ "a withdrawal" ])
  @ if List.exists daycare moves then [ "a Day Care move" ] else []

(* The borrowed shinies whose slot is filled again. *)
let given_back ?dir save (t : F.t) =
  let* borrowed = Living_dex_borrowed.load ?dir save in
  let back (species, _) =
    List.exists
      (fun (r : F.row) -> r.species = species && r.status = F.Filled)
      t.rows
  in
  let after = List.filter (fun b -> not (back b)) borrowed in
  if after = borrowed then Ok () else Living_dex_borrowed.store ?dir save after

let names_of deposits =
  String.concat ", " (List.map (fun (d : D.deposit) -> d.species) deposits)

let summary deposits unknown =
  Printf.sprintf "living dex: %d deposit(s) recorded%s%s" (List.length deposits)
    (if deposits = [] then "" else " (" ^ names_of deposits ^ ")")
    (if unknown = [] then ""
     else "; stale, not known: " ^ String.concat "; " unknown)

let write ?dir save ~id (changes : D.changes) ~moves (t : F.t) =
  let* ledger = Dex_needs.load_ledger () in
  let* evolutions = Frlg_actions.Living_dex_evolutions.load () in
  let names = Frlg_actions.Text_data.species_names () in
  let t =
    if changes.withdrawals = [] then t
    else
      let since = Option.value t.F.stale_since ~default:(Dex_have.utc_now ()) in
      { t with F.stale_since = Some since }
  in
  let after, unknown =
    apply ~trades:(F.trade_steps ledger) names evolutions changes.deposits t
  in
  let unknown = unknown @ unfollowed changes moves in
  let stale_since =
    match (after.stale_since, unknown) with
    | None, _ :: _ -> Some (Dex_have.utc_now ())
    | since, _ -> since
  in
  let now = Dex_have.utc_now () in
  let after =
    { after with stale_since; updated_at = now; from = "pass of " ^ id }
  in
  let* () = F.write ?dir save after in
  let* () = given_back ?dir save after in
  Ok (summary changes.deposits unknown)

let record ?dir save ~id changes ~moves =
  let* file = F.load ?dir save in
  match file with
  | None -> Ok "living dex: no file to record the pass in"
  | Some _ when changes = D.none && unfollowed changes moves = [] ->
      Ok "living dex: no box changed"
  | Some t -> write ?dir save ~id changes ~moves t

let after_pass ?dir save ~id known =
  let say line = print_endline ("[Census] " ^ line) in
  let record (changes, moves) = record ?dir save ~id changes ~moves in
  match Result.bind known record with
  | Ok line -> say line
  | Error why -> (
      say ("living dex stale: " ^ why);
      match F.mark_stale ?dir save with
      | Ok () -> ()
      | Error e -> say ("living dex not marked stale: " ^ e))
