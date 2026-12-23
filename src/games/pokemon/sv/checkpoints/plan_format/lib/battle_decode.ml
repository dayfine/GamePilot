open Engine_plan_format.Plan_fields
module T = Sv_rules
module F = Json_field

let ( let* ) = F.( let* )

let int_or ~where ~default key args =
  match List.assoc_opt key args with
  | None -> Ok default
  | Some (`Int n) -> Ok n
  | Some _ -> F.error "%s%s must be an integer." where key

let default_battle_event_timeout_s = 240

(* [partner_heal]: a double's partner's rules ({!Sv_actions.Partner_heal}),
   written as [heal]'s ({!Heal_decode}), each an [hp_below] rule: the partner
   heals by the HP bars' shares alone. Absent, none. *)
let only_hp_below ~where rules =
  let hp_below (r : Heal_policy.Heal_rule.t) = r.trigger = Hp_below in
  if List.for_all hp_below rules then Ok rules
  else F.error "%spartner_heal rules must heal \"when\": \"hp_below\"." where

let partner_heal ~where args =
  match List.assoc_opt "partner_heal" args with
  | None -> Ok []
  | Some rules ->
      Result.bind
        (Heal_decode.heal_rules ~where:(where ^ "partner_heal: ")
           [ ("heal", rules) ])
        (only_hp_below ~where)

(* [trainer_battle]: optional [heal] or [heal_max_uses] ({!Heal_decode}),
   [partner_heal] (a double's partner, as above),
   [terastallize], [confirm_intro], [end_on_dialog] and [double] (default
   false), [event_timeout_s] (default 240), [moves] and, for a double's partner, [partner_moves]
   ({!Move_slots_decode}). *)
let trainer_battle ~where args =
  let* () =
    known_fields_only ~where
      [
        "heal";
        "heal_max_uses";
        "partner_heal";
        "terastallize";
        "terastallize_every_turn";
        "confirm_intro";
        "end_on_dialog";
        "event_timeout_s";
        "double";
        "moves";
        "partner_moves";
      ]
      args
  in
  let* heal = Heal_decode.heal_rules ~where args in
  let* partner_heal = partner_heal ~where args in
  let* terastallize = F.bool_or ~where ~default:false "terastallize" args in
  let* terastallize_every_turn =
    F.bool_or ~where ~default:false "terastallize_every_turn" args
  in
  let* confirm_intro = F.bool_or ~where ~default:false "confirm_intro" args in
  let* end_on_dialog = F.bool_or ~where ~default:false "end_on_dialog" args in
  let* event_timeout_s =
    int_or ~where ~default:default_battle_event_timeout_s "event_timeout_s" args
  in
  let* double = F.bool_or ~where ~default:false "double" args in
  let* moves = Move_slots_decode.move_slots ~where args in
  let* partner_moves = Move_slots_decode.partner_move_slots ~where args in
  let battle : T.Action.battle =
    Trainer_battle
      {
        heal;
        partner_heal;
        terastallize = terastallize || terastallize_every_turn;
        terastallize_every_turn;
        confirm_intro;
        end_on_dialog;
        event_timeout_s;
        double;
        moves;
        partner_moves;
      }
  in
  Ok (T.Action.Battle battle)

let titan_end ~where args =
  let* name = F.string_opt ~where "end" args in
  match name with
  | None -> Ok T.Action.Closing_dialog
  | Some name -> (
      match T.Action.titan_end_of_name name with
      | Some ends -> Ok ends
      | None -> F.error "%send must be \"dialog\" or \"overworld\"." where)

let double_phases ~where ~phases args =
  match List.assoc_opt "double_phases" args with
  | None -> Ok []
  | Some (`List items) ->
      let in_range = function
        | `Int p when p >= 1 && p <= phases -> Some p
        | _ -> None
      in
      let ps = List.filter_map in_range items in
      if List.length ps = List.length items then Ok ps
      else
        F.error "%sdouble_phases must be phase numbers from 1 to %d." where
          phases
  | Some _ -> F.error "%sdouble_phases must be a list of phase numbers." where

let ability_of_word ~where name =
  match T.Walk_args.ability_of_name name with
  | Some ability -> Ok ability
  | None -> F.error "%sunlocks: unknown ability %S." where name

let unlocks ~where args =
  match List.assoc_opt "unlocks" args with
  | None -> Ok []
  | Some json ->
      let* names = F.strings (where ^ "unlocks") json in
      F.map_list (ability_of_word ~where) names

(* [titan_battle]: optional [phases] (default 1, at least 1), [end]
   (["dialog"], the default, or ["overworld"]), [double_phases] and [unlocks]
   (ability names, as [Walk_args.ability_name] writes them). *)
let titan_battle ~where args =
  let* () =
    known_fields_only ~where
      [ "phases"; "end"; "double_phases"; "unlocks"; "moves" ]
      args
  in
  let* phases = int_or ~where ~default:1 "phases" args in
  let* ends = titan_end ~where args in
  if phases < 1 then F.error "%sphases must be at least 1." where
  else
    let* double_phases = double_phases ~where ~phases args in
    let* unlocks = unlocks ~where args in
    let* moves = Move_slots_decode.move_slots ~where args in
    Ok
      (T.Action.Battle
         (Titan_battle { phases; ends; double_phases; unlocks; moves }))
