module D = Frlg_checkpoints.Box_deposits
module F = Living_dex_file
module T = Frlg_actions.Deposit_target

let ( let* ) = Result.bind

type placed = Into of Frlg_actions.Living_dex_plan.slot | Unknown of string

let fill ?(trades = []) (slot : Frlg_actions.Living_dex_plan.slot) ~species
    ~shiny (t : F.t) =
  let rows =
    List.map
      (fun (r : F.row) ->
        if r.box = slot.box && r.pos = slot.pos then
          F.stored ~trades r species shiny
        else r)
      t.rows
  in
  { t with rows }

let place names (d : D.deposit) =
  match T.choice names d.species d.target with
  | Error cause -> Unknown (d.species ^ ": " ^ cause.detail)
  | Ok c -> Into c.slot

let apply ?trades names deposits t =
  List.fold_left
    (fun (t, unknown) (d : D.deposit) ->
      match place names d with
      | Into slot ->
          (fill ?trades slot ~species:d.species ~shiny:d.shiny t, unknown)
      | Unknown why -> (t, unknown @ [ why ]))
    (t, []) deposits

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
  let names = Frlg_actions.Text_data.species_names () in
  let* borrowed = Living_dex_borrowed.load ?dir save in
  let lent = Living_dex_lending.apply changes.withdrawals moves t borrowed in
  let after, unknown =
    apply ~trades:(F.trade_steps ledger) names changes.deposits lent.file
  in
  let unknown = lent.unknown @ unknown in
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
  let* () =
    if lent.borrowed = borrowed then Ok ()
    else Living_dex_borrowed.store ?dir save lent.borrowed
  in
  let* () = given_back ?dir save after in
  Ok (summary changes.deposits unknown)

let record ?dir save ~id changes ~moves =
  let* file = F.load ?dir save in
  match file with
  | None -> Ok "living dex: no file to record the pass in"
  | Some _ when changes = D.none && moves = [] ->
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
