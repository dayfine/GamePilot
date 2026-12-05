let capacity = 30
let columns = 6
let box_count = 300
let slot_numbers = List.init capacity (fun i -> i + 1)

type place = { box : int; slot : int }
type pokemon = { national : int; form : string; games : string list }
type observation = Unknown | Empty | Occupied of pokemon
type observed = (int * observation list) list

let observed boxes = boxes

let observe boxes place =
  match List.assoc_opt place.box boxes with
  | None -> Unknown
  | Some _ when place.slot < 1 -> Unknown
  | Some slots ->
      Option.value (List.nth_opt slots (place.slot - 1)) ~default:Unknown

let show_place place =
  Printf.sprintf "HOME box %d, slot %d" place.box place.slot
