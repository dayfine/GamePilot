type t = { box : int; row : int; count : int }

let boxes = 32

(* A box's grid, as Sv_readers.Box_screen reads it: 5 rows of 6 slots. *)
let rows = 5
let columns = 6
let within ~lo ~hi n = n >= lo && n <= hi

let make ~box ~row ~count =
  if not (within ~lo:1 ~hi:boxes box) then
    Error (Printf.sprintf "transfer zone: box %d is not 1 to %d." box boxes)
  else if not (within ~lo:0 ~hi:(rows - 1) row) then
    Error
      (Printf.sprintf "transfer zone: row %d is not 0 to %d." row (rows - 1))
  else if not (within ~lo:1 ~hi:columns count) then
    Error
      (Printf.sprintf "transfer zone: %d slots is not 1 to %d." count columns)
  else Ok { box; row; count }

(* Box 1 fills with new catches; 31 is two L presses from it. *)
let default_box = 31
let default ~count = make ~box:default_box ~row:0 ~count
let to_string z = Printf.sprintf "transfer zone box %d row %d" z.box z.row

let check z ~slot ~full =
  let bad col = slot col <> Some full in
  match List.find_opt bad (List.init z.count Fun.id) with
  | None -> Ok ()
  | Some col ->
      Error
        (Printf.sprintf "%s slot %d %s." (to_string z) col
           (match slot col with
           | None -> "not read"
           | Some _ -> if full then "not filled" else "not empty"))

let check_empty z ~slot = check z ~slot ~full:false
let check_filled z ~slot = check z ~slot ~full:true
