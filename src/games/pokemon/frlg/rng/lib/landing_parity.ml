(* The parity a sequence's misses keep landing on (see the .mli). *)

type parity = Even | Odd
type t = { parity : parity; misses : int }

let ( let* ) = Result.bind
let min_misses = 2
let of_advance a = if a land 1 = 0 then Even else Odd

let observe record ~aimed ~landed =
  let parity = of_advance landed in
  let off_aim = if of_advance aimed <> parity then 1 else 0 in
  match record with
  | Some r when r.parity = parity -> Some { r with misses = r.misses + off_aim }
  | _ -> if off_aim = 0 then None else Some { parity; misses = off_aim }

let locked = function
  | Some r when r.misses >= min_misses -> Some r.parity
  | _ -> None

let accepts locked advance =
  match locked with None -> true | Some p -> of_advance advance = p

let parity_name = function Even -> "even" | Odd -> "odd"

let to_json r =
  `Assoc
    [ ("parity", `String (parity_name r.parity)); ("misses", `Int r.misses) ]

let parity_of_json ~ctx = function
  | Some (`String "even") -> Ok Even
  | Some (`String "odd") -> Ok Odd
  | _ -> Error (ctx ^ ".parity must be \"even\" or \"odd\"")

let of_json ~ctx j =
  let* fields = Json_field.as_object ctx j in
  let* parity = parity_of_json ~ctx (List.assoc_opt "parity" fields) in
  let* misses = Json_field.int ~where:(ctx ^ ": ") "misses" fields in
  Ok { parity; misses }
