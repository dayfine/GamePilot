module D = Frlg_checkpoints.Box_deposits
module F = Living_dex_file
module L = Living_dex_lending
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

let deposit ?trades names (t : L.t) (d : D.deposit) =
  match place names d with
  | Into slot ->
      let file = fill ?trades slot ~species:d.species ~shiny:d.shiny t.file in
      L.give_back { t with file }
  | Unknown why -> { t with unknown = t.unknown @ [ why ] }

let apply ?trades names changes file borrowed =
  List.fold_left
    (fun t -> function
      | D.Withdrawn w -> L.withdraw t w
      | D.Deposited d -> deposit ?trades names t d
      | D.Moved m -> L.move t m
      (* Only a holding or intake box is emptied: none has a living-dex slot. *)
      | D.Emptied _ -> t)
    (L.start file borrowed) changes

let summary changes unknown =
  let stored = D.(function Deposited d -> Some d.species | _ -> None) in
  let stored = List.filter_map stored changes in
  Printf.sprintf "living dex: %d deposit(s) recorded%s%s" (List.length stored)
    (if stored = [] then "" else " (" ^ String.concat ", " stored ^ ")")
    (if unknown = [] then ""
     else "; stale, not known: " ^ String.concat "; " unknown)

let write ?dir save ~id changes (t : F.t) =
  let* ledger = Dex_needs.load_ledger () in
  let names = Frlg_actions.Text_data.species_names () in
  let* borrowed = Living_dex_borrowed.load ?dir save in
  let after = apply ~trades:(F.trade_steps ledger) names changes t borrowed in
  let now = Dex_have.utc_now () in
  let stale_since =
    match (after.file.stale_since, after.unknown) with
    | None, _ :: _ -> Some now
    | since, _ -> since
  in
  let file =
    { after.file with stale_since; updated_at = now; from = "pass of " ^ id }
  in
  let* () = F.write ?dir save file in
  let* () =
    if after.borrowed = borrowed then Ok ()
    else Living_dex_borrowed.store ?dir save after.borrowed
  in
  Ok (summary changes after.unknown)

let record ?dir save ~id changes =
  let* file = F.load ?dir save in
  match file with
  | None -> Ok "living dex: no file to record the pass in"
  | Some _ when changes = [] -> Ok "living dex: no box changed"
  | Some t -> write ?dir save ~id changes t

let after_pass ?dir save ~id known =
  let say line = print_endline ("[Census] " ^ line) in
  match Result.bind known (record ?dir save ~id) with
  | Ok line -> say line
  | Error why -> (
      say ("living dex stale: " ^ why);
      match F.mark_stale ?dir save with
      | Ok () -> ()
      | Error e -> say ("living dex not marked stale: " ^ e))
