(* The parity a sequence's misses keep landing on. The in-game wait runs at
   two advances per frame ({!Rng_timings.switch}'s ingame_advances_per_frame),
   so landings can keep one parity whatever the in-game or CSF offset. A miss
   counts when it landed an odd number of advances off its aim. The fork's
   PokemonFRLG_RngCalibration.cpp and PokemonFRLG_WildRng.cpp have no parity
   filter. *)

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
