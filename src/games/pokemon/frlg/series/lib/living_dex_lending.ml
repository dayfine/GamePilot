(* Withdrawals and Day Care moves of living-dex shinies, followed in the
   living dex and borrowed files without a census. *)

module D = Frlg_checkpoints.Box_deposits
module F = Living_dex_file
module B = Living_dex_borrowed

type t = { file : F.t; borrowed : B.t; unknown : string list }

let row_of (file : F.t) species =
  List.find_opt (fun (r : F.row) -> r.species = species) file.rows

let has_status status file species =
  match row_of file species with Some r -> r.status = status | None -> false

(* The row the withdrawal took: its species' own, filled, at the slot it
   named. *)
let from_own_slot file (w : D.withdrawal) =
  match (w.from, row_of file w.species) with
  | Some slot, Some r ->
      r.status = F.Filled && r.box = slot.box && r.pos = slot.pos
  | _ -> false

(* A named slot no row has (Box 1): the living dex keeps nothing there. *)
let outside_living_dex (file : F.t) (w : D.withdrawal) =
  match w.from with
  | None -> false
  | Some slot ->
      not
        (List.exists
           (fun (r : F.row) -> r.box = slot.box && r.pos = slot.pos)
           file.rows)

let withdraw t (w : D.withdrawal) =
  if from_own_slot t.file w then
    { t with borrowed = B.borrow w.species B.Party t.borrowed }
  else if outside_living_dex t.file w then t
  else
    {
      t with
      unknown = t.unknown @ [ w.species ^ ": a withdrawal from another slot" ];
    }

(* A Day Care move of [species] to [where]: a borrowed shiny moves; one
   still in its slot is not the member that moved, nor is one the living dex
   does not have (an egg parent from Box 1). *)
let move where t species =
  if List.mem_assoc species t.borrowed then
    { t with borrowed = B.borrow species where t.borrowed }
  else if
    has_status F.Filled t.file species || has_status F.Empty t.file species
  then t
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
