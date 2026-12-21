(* Withdrawals and Day Care moves of living-dex shinies, followed in the
   living dex and borrowed files without a census. *)

module D = Frlg_checkpoints.Box_deposits
module F = Living_dex_file
module B = Living_dex_borrowed

type t = { file : F.t; borrowed : B.t; unknown : string list }

let row_of (file : F.t) species =
  List.find_opt (fun (r : F.row) -> r.species = species) file.rows

let filled file species =
  match row_of file species with Some r -> r.status = F.Filled | None -> false

(* The row the withdrawal took: its species' own, filled, at the slot it
   named. *)
let from_own_slot file (w : D.withdrawal) =
  match (w.from, row_of file w.species) with
  | Some slot, Some r ->
      r.status = F.Filled && r.box = slot.box && r.pos = slot.pos
  | _ -> false

let withdraw t (w : D.withdrawal) =
  if from_own_slot t.file w then
    { t with borrowed = B.borrow w.species B.Party t.borrowed }
  else
    {
      t with
      unknown = t.unknown @ [ w.species ^ ": a withdrawal from another slot" ];
    }

(* A Day Care move of [species] to [where]: a borrowed shiny moves; one
   still in its slot is not the member that moved. *)
let move where t species =
  if List.mem_assoc species t.borrowed then
    { t with borrowed = B.borrow species where t.borrowed }
  else if filled t.file species then t
  else { t with unknown = t.unknown @ [ species ^ ": a Day Care move" ] }

let apply_move t = function
  | D.Leaves species -> List.fold_left (move B.Daycare) t species
  | D.Takes species -> move B.Party t species
  | D.Swaps _ | D.Swaps_to _ -> t

(* Each borrowed shiny's row: out of its slot, borrowed where it is. *)
let show borrowed (r : F.row) =
  match List.assoc_opt r.species borrowed with
  | Some where ->
      { r with there = None; shiny = None; status = F.Borrowed where }
  | None -> r

let apply withdrawals moves file borrowed =
  let t =
    List.fold_left withdraw { file; borrowed; unknown = [] } withdrawals
  in
  let t = List.fold_left apply_move t moves in
  {
    t with
    file = { t.file with rows = List.map (show t.borrowed) t.file.rows };
  }
