(* GamePilot's own: the fork's EggRng takes its held and pickup seeds as
   options; GamePilot searches the seed table for them unless a plan pins
   one. *)

module J = Json_field

let ( let* ) = Result.bind
let seed_mask = 0xffff

let of_hex text =
  match int_of_string_opt ("0x" ^ String.trim text) with
  | Some seed when seed >= 0 && seed <= seed_mask -> Ok seed
  | _ -> Error (Printf.sprintf "is %s, not a 16-bit hex seed" text)

let decode ~where key args =
  let* text = J.string_opt ~where key args in
  match text with
  | None -> Ok None
  | Some t ->
      of_hex t |> Result.map Option.some
      |> Result.map_error (Printf.sprintf "%s%s %s" where key)

let decode_both ~where args =
  let* held = decode ~where "held_seed" args in
  let* pickup = decode ~where "pickup_seed" args in
  Ok (held, pickup)

let range ~seeds pin (min_advance, max_advance) :
    (Frlg_rng.Egg_search.range, string) result =
  let all = Array.to_list seeds in
  match pin with
  | None -> Ok { seeds = all; min_advance; max_advance }
  | Some seed when List.mem seed all ->
      Ok { seeds = [ seed ]; min_advance; max_advance }
  | Some seed -> Error (Printf.sprintf "seed %04X is not in the table" seed)
