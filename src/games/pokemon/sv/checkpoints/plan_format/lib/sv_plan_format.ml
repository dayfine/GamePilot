open Engine_plan_format.Plan_fields
module T = Sv_rules
module F = Json_field

let pose_of_plan = Engine_plan_format.Zone_pose_decode.pose_of_plan
let start_of_plan = pose_of_plan
let ( let* ) = F.( let* )

let no_args_action action ~where args =
  Result.map (fun () -> action) (known_fields_only ~where [] args)

let walk ~where args =
  Result.map (fun walk -> T.Action.Walk walk) (Walk_decode.walk ~where args)

let button_of_name ~where name =
  match T.Action.button_of_name name with
  | Some b -> Ok b
  | None -> F.error "%sunknown button %S." where name

let button_field ~where args =
  let* name = F.string ~where "button" args in
  button_of_name ~where name

(* [mash_until_overworld]: optional [button] (default ["A"]), [b_after_a]
   (default false) and [stop_on_overworld] (default false). *)
let mash_until_overworld ~where args =
  let* () =
    known_fields_only ~where [ "button"; "b_after_a"; "stop_on_overworld" ] args
  in
  let* button =
    match F.string_opt ~where "button" args with
    | Error _ as e -> e
    | Ok None -> Ok T.Action.A
    | Ok (Some name) -> button_of_name ~where name
  in
  let* b_after_a = F.bool_or ~where ~default:false "b_after_a" args in
  let* stop_on_overworld =
    F.bool_or ~where ~default:false "stop_on_overworld" args
  in
  Ok (T.Action.Mash_until_overworld { button; b_after_a; stop_on_overworld })

let int_or ~where ~default key args =
  match List.assoc_opt key args with
  | None -> Ok default
  | Some (`Int n) -> Ok n
  | Some _ -> F.error "%s%s must be an integer." where key

let default_press_wait_ms = 800

let press_button ~where args =
  let* () = known_fields_only ~where [ "button"; "count"; "wait_ms" ] args in
  let* button = button_field ~where args in
  let* count = int_or ~where ~default:1 "count" args in
  let* wait_ms = int_or ~where ~default:default_press_wait_ms "wait_ms" args in
  if count < 1 then F.error "%scount must be at least 1." where
  else if wait_ms < 0 then F.error "%swait_ms must be non-negative." where
  else Ok (T.Action.Press_button { button; count; wait_ms })

let mash_button ~where args =
  let* () =
    known_fields_only ~where [ "button"; "duration_ms"; "wait_ms" ] args
  in
  let* button = button_field ~where args in
  let* duration_ms = F.int ~where "duration_ms" args in
  let* wait_ms = int_or ~where ~default:0 "wait_ms" args in
  if duration_ms < 1 then F.error "%sduration_ms must be positive." where
  else if wait_ms < 0 then F.error "%swait_ms must be non-negative." where
  else Ok (T.Action.Mash_button { button; duration_ms; wait_ms })

(* The fork's mashes under the hide-and-seek's triangle watcher
   (PokemonSV_AutoStory_Segment_22.cpp, checkpoint 52): A for 200 s into it, B
   for 100 s after each battle. *)
let a_into_hide_and_seek_ms = 200_000
let b_after_hide_and_seek_battle_ms = 100_000

let default_white_triangle_limit_ms = function
  | T.Action.A -> a_into_hide_and_seek_ms
  | _ -> b_after_hide_and_seek_battle_ms

(* A plan's [mash_until_white_triangle]: [button] ("A" or "B") and optional
   [limit_ms] (positive, default as above). *)
let mash_until_white_triangle ~where args =
  let* () = known_fields_only ~where [ "button"; "limit_ms" ] args in
  let* button = button_field ~where args in
  let* () =
    match button with
    | T.Action.A | B -> Ok ()
    | _ -> F.error "%sbutton must be \"A\" or \"B\"." where
  in
  let default = default_white_triangle_limit_ms button in
  let* limit_ms = int_or ~where ~default "limit_ms" args in
  if limit_ms < 1 then F.error "%slimit_ms must be positive." where
  else Ok (T.Action.Mash_until_white_triangle { button; limit_ms })

(* A plan's [mash_until_prompt]: optional [settle_ms] (how long a box stays
   without its arrow to be a prompt) and [limit_ms] (60 s by default), both
   positive. *)
let default_prompt_settle_ms = 2_000
let default_prompt_limit_ms = 60_000

let mash_until_prompt ~where args =
  let* () = known_fields_only ~where [ "settle_ms"; "limit_ms" ] args in
  let* settle_ms =
    int_or ~where ~default:default_prompt_settle_ms "settle_ms" args
  in
  let* limit_ms =
    int_or ~where ~default:default_prompt_limit_ms "limit_ms" args
  in
  if settle_ms < 1 then F.error "%ssettle_ms must be positive." where
  else if limit_ms < 1 then F.error "%slimit_ms must be positive." where
  else Ok (T.Action.Mash_until_prompt { settle_ms; limit_ms })

let zoom_of_name ~where = function
  | "keep" -> Ok T.Action.Keep_zoom
  | "in" -> Ok T.Action.Zoom_in
  | "out" -> Ok T.Action.Zoom_out
  | other ->
      F.error "%sunknown zoom %S (expected keep, in, or out)." where other

let fly_place ~where key args =
  let* name = F.string ~where key args in
  let* table = Sv_fly_places.Fly_place_table.load () in
  match Sv_fly_places.Fly_place_table.find table name with
  | Ok _ -> Ok name
  | Error e -> F.error "%s%s: %s" where key e

(* [fly]: [from] and [to] places of the fly place table and optional [zoom]
   (["keep"], the default, ["in"] or ["out"]); an unknown place, or two places
   with no measured way between them, is an error. *)
let fly ~where args =
  let* () = known_fields_only ~where [ "from"; "to"; "zoom" ] args in
  let* from = fly_place ~where "from" args in
  let* to_ = fly_place ~where "to" args in
  let* zoom_name = F.string_opt ~where "zoom" args in
  let* zoom =
    match zoom_name with
    | None -> Ok T.Action.Keep_zoom
    | Some s -> zoom_of_name ~where s
  in
  let* table = Sv_fly_places.Fly_place_table.load () in
  match Sv_fly_places.Fly_place_table.route table ~from ~to_ with
  | Ok route -> Ok (T.Action.Fly { from; to_; zoom; route })
  | Error e -> F.error "%scannot fly from %s to %s: %s" where from to_ e

let move_slot_count = 4

let move_slots ~where args =
  match List.assoc_opt "moves" args with
  | None -> Ok T.Action.default_move_slots
  | Some (`List (_ :: _ as items)) ->
      let slot = function
        | `Int s when s >= 0 && s < move_slot_count -> Some s
        | _ -> None
      in
      let slots = List.filter_map slot items in
      if
        List.length slots = List.length items
        && List.length (List.sort_uniq compare slots) = List.length slots
      then Ok slots
      else
        F.error "%smoves must be distinct move slots from 0 to %d." where
          (move_slot_count - 1)
  | Some _ -> F.error "%smoves must be a non-empty list of move slots." where

let trainer_battle ~where args =
  let* () =
    known_fields_only ~where
      [
        "heal";
        "heal_max_uses";
        "terastallize";
        "confirm_intro";
        "end_on_dialog";
        "double";
        "moves";
      ]
      args
  in
  let* heal = Heal_decode.heal_rules ~where args in
  let* terastallize = F.bool_or ~where ~default:false "terastallize" args in
  let* confirm_intro = F.bool_or ~where ~default:false "confirm_intro" args in
  let* end_on_dialog = F.bool_or ~where ~default:false "end_on_dialog" args in
  let* double = F.bool_or ~where ~default:false "double" args in
  let* moves = move_slots ~where args in
  Ok
    (T.Action.Trainer_battle
       { heal; terastallize; confirm_intro; end_on_dialog; double; moves })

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
    let* moves = move_slots ~where args in
    Ok (T.Action.Titan_battle { phases; ends; double_phases; unlocks; moves })

module Stock = Sv_mart_stock.Mart_stock

let mart_line ~where obj =
  let* () = known_fields_only ~where [ "item"; "quantity" ] obj in
  let* line_item = F.string ~where "item" obj in
  let* quantity = F.int ~where "quantity" obj in
  Ok { Stock.line_item; quantity }

let budget ~where args =
  match List.assoc_opt "budget" args with
  | None -> Ok None
  | Some (`Int b) -> Ok (Some b)
  | Some _ -> F.error "%sbudget must be an integer." where

(* [mart]: [badges] (picks the stock of
   [src/games/pokemon/sv/mart_stock/pokecenter_stock.json]), [items] (each an
   [item] the stock sells and a [quantity]) and an optional [budget], as
   FRLG's [mart] writes its items and budget. *)
let mart ~where args =
  let* () = known_fields_only ~where [ "badges"; "items"; "budget" ] args in
  let* badges = F.int ~where "badges" args in
  let* lines = F.records ~where "items" args mart_line in
  let* budget = budget ~where args in
  let* table = Stock.load () in
  let order =
    let* stock = Stock.stock table ~badges in
    Stock.order stock ~badges ~budget lines
  in
  match order with
  | Ok order -> Ok (T.Action.Mart order)
  | Error e -> F.error "%s%s" where e

let action_of_plan ~game:_ = function
  | "opening_movie" -> Some (no_args_action T.Action.Opening_movie)
  | "walk" -> Some walk
  | "press_button" -> Some press_button
  | "mash_button" -> Some mash_button
  | "mash_until_overworld" -> Some mash_until_overworld
  | "open_menu" -> Some (no_args_action T.Action.Open_menu)
  | "ensure_overworld" -> Some (no_args_action T.Action.Ensure_overworld)
  | "dismount" -> Some (no_args_action T.Action.Dismount)
  | "trainer_battle" -> Some trainer_battle
  | "titan_battle" -> Some titan_battle
  | "olive_roll" -> Some (no_args_action T.Action.Olive_roll)
  | "star_barrage" -> Some Barrage_decode.star_barrage
  | "fly" -> Some fly
  (* No args: fly to the flypoint the player stands at, as the fork's walks
     that end at a Pokémon Center prove their end. *)
  | "fly_to_overlapping_flypoint" ->
      Some (no_args_action T.Action.Fly_to_overlapping_flypoint)
  | "remember_moves" -> Some Remember_moves_decode.remember_moves
  | "lead_with" -> Some Remember_moves_decode.lead_with
  | "mash_until_white_triangle" -> Some mash_until_white_triangle
  | "mash_until_prompt" -> Some mash_until_prompt
  | "mart" -> Some mart
  | _ -> None

let postconditions_of_plan ~where obj = known_fields_only ~where [] obj
