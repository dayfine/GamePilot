open Engine_plan_format.Plan_fields
module F = Json_field
module Rule = Heal_policy.Heal_rule

let ( let* ) = F.( let* )

let int_at_least ~where ~min key args =
  match List.assoc_opt key args with
  | Some (`Int n) when n >= min -> Ok n
  | _ -> F.error "%sheal's %s must be an integer of at least %d." where key min

let stock ~where args =
  match List.assoc_opt "stock" args with
  | None -> Ok None
  | Some _ -> Result.map Option.some (int_at_least ~where ~min:1 "stock" args)

let when_error ~where =
  F.error "%sheal's when must be poisoned, hp_yellow or hp_below." where

let trigger ~where args =
  match List.assoc_opt "when" args with
  | Some (`String name) -> (
      match Rule.trigger_of_name name with
      | Some t -> Ok t
      | None -> when_error ~where)
  | _ -> when_error ~where

let max_percent = 100

let hp_below ~where ~trigger args =
  match (List.assoc_opt "hp_below" args, trigger) with
  | Some (`Int p), _ when p >= 1 && p <= max_percent -> Ok (Some p)
  | Some _, _ -> F.error "%sheal's hp_below must be a percent, 1 to 100." where
  | None, Rule.Hp_below -> F.error "%sheal when hp_below needs hp_below." where
  | None, _ -> Ok None

let use_error ~where = F.error "%sheal's use must be hp or poison_cure." where

let kind ~where = function
  | `String name -> (
      match Rule.item_kind_of_name name with
      | Some k -> Ok (Rule.Kind k)
      | None -> use_error ~where)
  | _ -> use_error ~where

(* A row, or a kind the game finds in its bag; a stock only counts a row. *)
let item ~where args =
  match (List.assoc_opt "use" args, List.mem_assoc "row" args) with
  | Some _, true -> F.error "%sheal gives row or use, not both." where
  | Some _, false when List.mem_assoc "stock" args ->
      F.error "%sheal's stock goes with a row, not use." where
  | Some name, false -> kind ~where name
  | None, _ ->
      Result.map (fun r -> Rule.Row r) (int_at_least ~where ~min:0 "row" args)

let rule_fields ~where args =
  let* () =
    known_fields_only ~where
      [ "row"; "use"; "when"; "max_uses"; "stock"; "hp_below" ]
      args
  in
  let* item = item ~where args in
  let* trigger = trigger ~where args in
  let* max_uses = int_at_least ~where ~min:1 "max_uses" args in
  let* stock = stock ~where args in
  let* hp_below = hp_below ~where ~trigger args in
  Ok { Rule.item; trigger; max_uses; stock; hp_below }

let rule ~where = function
  | `Assoc args -> rule_fields ~where args
  | _ -> F.error "%sheal must be a list of rule objects." where

let rec rules ~where = function
  | [] -> Ok []
  | item :: rest ->
      let* r = rule ~where item in
      let* rest = rules ~where rest in
      Ok (r :: rest)

let max_uses ~where args =
  match List.assoc_opt "heal_max_uses" args with
  | None -> Ok []
  | Some (`Int n) when n >= 0 -> Ok (Rule.of_max_uses n)
  | Some (`Int _) -> F.error "%sheal_max_uses must be non-negative." where
  | Some _ -> F.error "%sheal_max_uses must be an integer." where

let heal_rules ~where args =
  match (List.assoc_opt "heal" args, List.mem_assoc "heal_max_uses" args) with
  | Some _, true -> F.error "%sgive heal or heal_max_uses, not both." where
  | Some (`List items), false -> rules ~where items
  | Some _, false -> F.error "%sheal must be a list of rule objects." where
  | None, _ -> max_uses ~where args
