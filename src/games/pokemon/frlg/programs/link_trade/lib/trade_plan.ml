type pair = { left_slot : int; right_slot : int }
type mode = Straight | Cyclic_touch_trade | Round_trip_pairs
type t = { mode : mode; allow_evolution : bool; steps : pair list }

let ( let* ) = Result.bind
let min_slot = 1
let max_slot = 6

let opt ?(presence = Run_options.Optional) key value doc : Run_options.declared
    =
  { key; value; presence; doc }

let option_decls : Run_options.declared list =
  [
    opt "pairs" Text
      "comma-separated left:right party slot pairs (1-6), e.g. 1:1,2:2";
    opt "slots" Text
      "comma-separated left party slots (1-6) for cyclic touch-trade, e.g. \
       1,2,3,4,5";
    opt ~presence:(Default "1") "receiver_slot"
      (Int_range (min_slot, max_slot))
      "right party slot (1-6) holding the fodder Pokemon in cyclic touch-trade";
    opt ~presence:(Default "false") "touch_trade"
      (One_of [ "true"; "false" ])
      "true: return every traded Pokemon to its owner (cyclic k+1 with slots, \
       or round-trip with pairs)";
    opt ~presence:(Default "true") "allow_evolution"
      (One_of [ "true"; "false" ])
      "true: let trade evolutions finish; false: press B to cancel evolution";
  ]

let validate_slot ~label slot =
  if slot < min_slot || slot > max_slot then
    Error
      (Printf.sprintf "%s %d out of range (%d..%d)" label slot min_slot max_slot)
  else Ok slot

let validate_pair { left_slot; right_slot } =
  let* left_slot = validate_slot ~label:"left slot" left_slot in
  let* right_slot = validate_slot ~label:"right slot" right_slot in
  Ok { left_slot; right_slot }

let rec validate_list f = function
  | [] -> Ok []
  | x :: rest ->
      let* y = f x in
      let* ys = validate_list f rest in
      Ok (y :: ys)

let has_duplicates xs =
  let rec go seen = function
    | [] -> false
    | x :: rest -> List.mem x seen || go (x :: seen) rest
  in
  go [] xs

let first_duplicate xs =
  let rec go seen = function
    | [] -> None
    | x :: rest -> if List.mem x seen then Some x else go (x :: seen) rest
  in
  go [] xs

let all_equal = function
  | [] -> true
  | first :: rest -> List.for_all (( = ) first) rest

let straight ?(allow_evolution = true) pairs =
  if pairs = [] then Error "trade schedule cannot be empty"
  else
    let* steps = validate_list validate_pair pairs in
    Ok { mode = Straight; allow_evolution; steps }

let check_unique_slots slots =
  match first_duplicate slots with
  | Some dup ->
      Error
        (Printf.sprintf "duplicate slot %d in cyclic touch-trade schedule" dup)
  | None -> Ok slots

let build_cyclic_steps ~receiver = function
  | [] -> Error "cyclic touch-trade requires at least one slot"
  | first_slot :: _ as slots ->
      let to_pair left_slot = { left_slot; right_slot = receiver } in
      Ok (List.map to_pair slots @ [ to_pair first_slot ])

let cyclic_touch_trade ?(allow_evolution = true) ~slots ~receiver_slot () =
  let* validated = validate_list (validate_slot ~label:"slot") slots in
  let* receiver = validate_slot ~label:"receiver_slot" receiver_slot in
  let* unique = check_unique_slots validated in
  let* steps = build_cyclic_steps ~receiver unique in
  Ok { mode = Cyclic_touch_trade; allow_evolution; steps }

let build_round_trip ~allow_evolution validated =
  let lefts = List.map (fun p -> p.left_slot) validated in
  let rights = List.map (fun p -> p.right_slot) validated in
  let disjoint = (not (has_duplicates lefts)) && not (has_duplicates rights) in
  let single_receiver = (not (has_duplicates lefts)) && all_equal rights in
  if disjoint then
    Ok
      {
        mode = Round_trip_pairs;
        allow_evolution;
        steps = validated @ validated;
      }
  else if single_receiver then
    Ok
      {
        mode = Cyclic_touch_trade;
        allow_evolution;
        steps = validated @ [ List.hd validated ];
      }
  else
    Error
      "touch_trade=true with pairs requires disjoint left/right slots or a \
       single receiver slot with unique left slots"

let round_trip_pairs ?(allow_evolution = true) pairs =
  if pairs = [] then Error "trade schedule cannot be empty"
  else
    let* validated = validate_list validate_pair pairs in
    build_round_trip ~allow_evolution validated

let parse_int_token ~label raw =
  let trimmed = String.trim raw in
  match int_of_string_opt trimmed with
  | Some n -> Ok n
  | None -> Error (Printf.sprintf "invalid %s %S: expected integer" label raw)

let parse_pair_token raw =
  match String.split_on_char ':' (String.trim raw) with
  | [ left_raw; right_raw ] ->
      let* left_slot = parse_int_token ~label:"left slot" left_raw in
      let* right_slot = parse_int_token ~label:"right slot" right_raw in
      validate_pair { left_slot; right_slot }
  | _ ->
      Error
        (Printf.sprintf "invalid pair %S: expected left:right (e.g. 1:1)" raw)

let split_csv raw =
  let trimmed = String.trim raw in
  if trimmed = "" then [] else String.split_on_char ',' trimmed

let parse_pairs raw =
  match split_csv raw with
  | [] -> Error "pairs cannot be empty"
  | tokens -> validate_list parse_pair_token tokens

let parse_slots raw =
  match split_csv raw with
  | [] -> Error "slots cannot be empty"
  | tokens ->
      validate_list
        (fun tok ->
          let* slot = parse_int_token ~label:"slot" tok in
          validate_slot ~label:"slot" slot)
        tokens

let bool_opt opts key ~default =
  match Run_options.find opts key with
  | Some "true" -> Ok true
  | Some "false" -> Ok false
  | Some other ->
      Error (Printf.sprintf "invalid %s %S: expected true or false" key other)
  | None -> Ok default

let of_run_options opts =
  let* touch_trade = bool_opt opts "touch_trade" ~default:false in
  let* allow_evolution = bool_opt opts "allow_evolution" ~default:true in
  let receiver_slot =
    Option.value ~default:min_slot (Run_options.int opts "receiver_slot")
  in
  match (Run_options.find opts "pairs", Run_options.find opts "slots") with
  | Some _, Some _ -> Error "specify either pairs or slots, not both"
  | None, None ->
      Error "specify pairs (e.g. pairs=1:1,2:2) or slots (e.g. slots=1,2,3)"
  | Some raw_pairs, None ->
      let* pairs = parse_pairs raw_pairs in
      if touch_trade then round_trip_pairs ~allow_evolution pairs
      else straight ~allow_evolution pairs
  | None, Some raw_slots ->
      if not touch_trade then
        Error "slots requires touch_trade=true (use pairs for straight swaps)"
      else
        let* slots = parse_slots raw_slots in
        cyclic_touch_trade ~allow_evolution ~slots ~receiver_slot ()

let of_raw_options raw =
  let* opts = Run_options.check option_decls raw in
  of_run_options opts
