type t = {
  full_restore : int;
  x_special : int;
  x_speed : int;
  x_accuracy : int;
  guard_spec : int;
  elixir : int;
  hyper_potion : int;
  full_heal : int;
}

let make ?(full_restore = 0) ?(x_special = 0) ?(x_speed = 0) ?(x_accuracy = 0)
    ?(guard_spec = 0) ?(elixir = 0) ?(hyper_potion = 0) ?(full_heal = 0) () =
  {
    full_restore;
    x_special;
    x_speed;
    x_accuracy;
    guard_spec;
    elixir;
    hyper_potion;
    full_heal;
  }

let empty = make ()

let left b = function
  | "full-restore" -> Some b.full_restore
  | "x-special" -> Some b.x_special
  | "x-speed" -> Some b.x_speed
  | "x-accuracy" -> Some b.x_accuracy
  | "guard-spec" -> Some b.guard_spec
  | "elixir" | "max-elixir" -> Some b.elixir
  | "hyper-potion" | "max-potion" -> Some b.hyper_potion
  | "full-heal" -> Some b.full_heal
  | _ -> None

let dec n = if n > 0 then n - 1 else 0

let spend b = function
  | "full-restore" -> { b with full_restore = dec b.full_restore }
  | "x-special" -> { b with x_special = dec b.x_special }
  | "x-speed" -> { b with x_speed = dec b.x_speed }
  | "x-accuracy" -> { b with x_accuracy = dec b.x_accuracy }
  | "guard-spec" -> { b with guard_spec = dec b.guard_spec }
  | "elixir" | "max-elixir" -> { b with elixir = dec b.elixir }
  | "hyper-potion" | "max-potion" ->
      { b with hyper_potion = dec b.hyper_potion }
  | "full-heal" -> { b with full_heal = dec b.full_heal }
  | _ -> b

let bag_count bag item = Option.value (List.assoc_opt item bag) ~default:0

let spend_bag bag item =
  List.map (fun (k, v) -> if k = item then (k, dec v) else (k, v)) bag

let within ~bag ~budget item =
  if bag_count bag item <= 0 then false
  else
    match budget with
    | None -> true
    | Some b -> ( match left b item with None -> true | Some n -> n > 0)

let to_string b =
  Printf.sprintf
    "FR %d, X Sp %d, X Spe %d, X Acc %d, GS %d, Elixir %d, Hyper %d, FH %d"
    b.full_restore b.x_special b.x_speed b.x_accuracy b.guard_spec b.elixir
    b.hyper_potion b.full_heal
