let pokedex_seen = "pokedex_seen"
let pokedex_not_seen = "pokedex_not_seen"
let pokedex_caught = "pokedex_caught"
let party_slot_holds_mail = "party_slot_holds_mail"
let party_has_species = "party_has_species"
let bag_has_item = "bag_has_item"
let coins_at_least = "coins_at_least"
let on_map = "on_map"
let route12_snorlax_gone = "route12_snorlax_gone"
let option_prefix = "option:"
let max_party_slot = 6

let option_holds options condition =
  if not (String.starts_with ~prefix:option_prefix condition) then None
  else
    let body =
      String.sub condition
        (String.length option_prefix)
        (String.length condition - String.length option_prefix)
    in
    match String.index_opt body '=' with
    | None -> Some false
    | Some i when i > 0 && body.[i - 1] = '!' ->
        let key = String.sub body 0 (i - 1) in
        let want = String.sub body (i + 1) (String.length body - i - 1) in
        Some (Run_options.find options key <> Some want)
    | Some i ->
        let key = String.sub body 0 i in
        let want = String.sub body (i + 1) (String.length body - i - 1) in
        Some (Run_options.find options key = Some want)

type pokedex_want = Seen | Not_seen | Caught
type pokedex = { species : string list; want : pokedex_want }

type t =
  | Pokedex of pokedex
  | Party_mail of int
  | Party_species of string
  | Bag_item of { slug : string; min_qty : int }
  | Coins of int
  | Route12_snorlax_gone
  | Other

let on_map_arg condition =
  let prefix = on_map ^ ":" in
  if String.starts_with ~prefix condition then
    Some
      (String.sub condition (String.length prefix)
         (String.length condition - String.length prefix))
  else None

let unknown_map known m =
  if List.mem m known then Ok ()
  else Error (Printf.sprintf "skip_if on_map:%s: %s is no Fly destination" m m)

let check_on_map ~fly_maps conditions =
  match List.filter_map on_map_arg conditions with
  | [] -> Ok ()
  | named ->
      let check known =
        List.fold_left
          (fun ok m -> Result.bind ok (fun () -> unknown_map known m))
          (Ok ()) named
      in
      Result.bind (fly_maps ()) check

let split_prefix condition =
  match String.index_opt condition ':' with
  | None -> None
  | Some i ->
      let kind = String.sub condition 0 i in
      let arg =
        String.sub condition (i + 1) (String.length condition - i - 1)
      in
      Some (kind, arg)

let pokedex_want_of_prefix k =
  if k = pokedex_seen then Some Seen
  else if k = pokedex_not_seen then Some Not_seen
  else if k = pokedex_caught then Some Caught
  else None

let parse_slot condition arg =
  match int_of_string_opt arg with
  | Some n when 1 <= n && n <= max_party_slot -> Ok (Party_mail n)
  | _ ->
      Error
        (Printf.sprintf "skip_if %s: %s is not a party slot (1..%d)" condition
           arg max_party_slot)

let parse_positive arg =
  match int_of_string_opt arg with Some n when n >= 1 -> Some n | _ -> None

let parse_party_species condition slug =
  if slug = "" then
    Error (Printf.sprintf "skip_if %s: species slug is empty" condition)
  else Ok (Party_species slug)

let parse_bag_arg arg =
  match String.split_on_char ':' arg with
  | [ slug; qty ] when slug <> "" ->
      Option.map (fun min_qty -> (slug, min_qty)) (parse_positive qty)
  | _ -> None

let parse_bag_item condition arg =
  match parse_bag_arg arg with
  | Some (slug, min_qty) -> Ok (Bag_item { slug; min_qty })
  | None ->
      Error
        (Printf.sprintf "skip_if %s: expected <item-slug>:<min_qty>=1" condition)

let parse_coins condition arg =
  match parse_positive arg with
  | Some n -> Ok (Coins n)
  | None ->
      Error
        (Printf.sprintf "skip_if %s: %s is not a positive coin count" condition
           arg)

let parse_prefixed condition kind arg =
  match pokedex_want_of_prefix kind with
  | Some want -> Ok (Pokedex { species = String.split_on_char ',' arg; want })
  | None ->
      if kind = party_slot_holds_mail then parse_slot condition arg
      else if kind = party_has_species then parse_party_species condition arg
      else if kind = bag_has_item then parse_bag_item condition arg
      else if kind = coins_at_least then parse_coins condition arg
      else Ok Other

let parse condition =
  match split_prefix condition with
  | Some (kind, arg) -> parse_prefixed condition kind arg
  | None ->
      if condition = route12_snorlax_gone then Ok Route12_snorlax_gone
      else Ok Other

let reads_pokedex condition =
  match parse condition with Ok (Pokedex _) -> true | _ -> false

let reads_species condition =
  match split_prefix condition with
  | Some (k, _) -> reads_pokedex condition || k = party_has_species
  | None -> false

let check_syntax condition = Result.map ignore (parse condition)

let unknown_pokedex condition slug =
  Error
    (Printf.sprintf "skip_if %s: %s is no Kanto Pokedex species" condition slug)

let unknown_species condition slug =
  Error (Printf.sprintf "skip_if %s: %s is no FireRed species" condition slug)

let check_parsed species condition = function
  | Pokedex { species = slugs; _ } ->
      let unknown slug = Pokedex_entry.number_of species slug = None in
      Option.fold ~none:(Ok ())
        ~some:(unknown_pokedex condition)
        (List.find_opt unknown slugs)
  | Party_species slug ->
      if List.assoc_opt slug species = None then unknown_species condition slug
      else Ok ()
  | Party_mail _ | Bag_item _ | Coins _ | Route12_snorlax_gone | Other -> Ok ()

let check species condition =
  Result.bind (parse condition) (check_parsed species condition)
