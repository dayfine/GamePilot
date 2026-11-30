type item = { name : string; row : int; count : int }
type t = { items : item list; used : (string * int) list }

let empty = { items = []; used = [] }

let check_item seen (it : item) =
  if it.count < 0 then Error (Printf.sprintf "%s: count %d" it.name it.count)
  else if it.row < 0 then Error (Printf.sprintf "%s: row %d" it.name it.row)
  else if it.count > 0 && List.mem it.row seen then
    Error (Printf.sprintf "%s: row %d is another medicine's" it.name it.row)
  else Ok (if it.count > 0 then it.row :: seen else seen)

let make items =
  let rec check seen = function
    | [] -> Ok { items; used = [] }
    | it :: rest -> (
        match check_item seen it with
        | Ok seen -> check seen rest
        | Error e -> Error e)
  in
  check [] items

let used_of t name = Option.value ~default:0 (List.assoc_opt name t.used)
let left t (it : item) = it.count - used_of t it.name

(* An item used up leaves the pocket, and the rows below it move up one. *)
let gone_above t (it : item) =
  List.length
    (List.filter
       (fun (other : item) ->
         other.count > 0 && left t other <= 0 && other.row < it.row)
       t.items)

let row t name =
  match List.find_opt (fun (it : item) -> it.name = name) t.items with
  | Some it when left t it > 0 -> Some (it.row - gone_above t it)
  | Some _ | None -> None

let held t =
  List.filter_map
    (fun (it : item) ->
      let n = left t it in
      if n > 0 then Some (it.name, n) else None)
    t.items

let use t name =
  { t with used = (name, used_of t name + 1) :: List.remove_assoc name t.used }
