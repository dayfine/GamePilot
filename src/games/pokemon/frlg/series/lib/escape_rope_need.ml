(* Whether the bag holds the Escape Ropes a checkpoint leaves by. *)

module Need = Frlg_checkpoints.Need

let ( let* ) = Result.bind
let escape_rope = "escape-rope"

let of_plan ~options plan =
  let* stocks = Frlg_actions.Mart_plan.load () in
  let* needs =
    Frlg_checkpoints.Plan_needs.needs ~options stocks ~before:None plan
  in
  let ropes = function
    | Need.Item_at_least { item; count; _ } when item = escape_rope -> count
    | _ -> 0
  in
  Ok (List.fold_left (fun most need -> max most (ropes need)) 0 needs)

let judge ~needed = function
  | Some held when held < needed ->
      Error
        (Printf.sprintf "it leaves by Escape Rope: needs %d, the bag holds %d"
           needed held)
  | Some _ | None -> Ok ()

let count ~log =
  let module R = Frlg_checkpoints.Postcondition_reads in
  let need = Need.Item_at_least { item = escape_rope; count = 1; for_ = "" } in
  let read = R.observe ~log (Frlg_checkpoints.Preflight.to_read [ need ]) in
  List.assoc_opt escape_rope read.items

let check ~log ~options plan =
  let* needed = of_plan ~options plan in
  if needed = 0 then Ok ()
  else
    let held = count ~log in
    if held = None then log "[Start] the Escape Ropes did not read";
    judge ~needed held
