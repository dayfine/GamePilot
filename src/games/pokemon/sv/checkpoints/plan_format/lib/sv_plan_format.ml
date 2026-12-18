open Engine_plan_format.Plan_fields
module T = Sv_rules
module F = Json_field

let pose_of_plan = Engine_plan_format.Zone_pose_decode.pose_of_plan
let start_of_plan = pose_of_plan
let ( let* ) = F.( let* )

let no_args_action action ~where args =
  Result.map (fun () -> action) (known_fields_only ~where [] args)

let walk ~where args =
  Result.map
    (fun walk -> T.Action.Move (Walk walk))
    (Walk_decode.walk ~where args)

let button_of_name ~where name =
  match T.Action.button_of_name name with
  | Some b -> Ok b
  | None -> F.error "%sunknown button %S." where name

let button_field ~where args =
  let* name = F.string ~where "button" args in
  button_of_name ~where name

let default_mash_limit_s = 360
let ms_per_s = 1_000

(* [mash_until_overworld]: optional [button] (default ["A"]), [b_after_a]
   (default false), [stop_on_overworld] (default false) and [limit_s] (default
   360). *)
let mash_until_overworld ~where args =
  let* () =
    known_fields_only ~where
      [ "button"; "b_after_a"; "stop_on_overworld"; "limit_s" ]
      args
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
  let* limit_s =
    match List.assoc_opt "limit_s" args with
    | None -> Ok default_mash_limit_s
    | Some (`Int n) when n >= 1 -> Ok n
    | Some _ -> F.error "%slimit_s must be a positive integer." where
  in
  Ok
    (T.Action.Dialog
       (Mash_until_overworld
          {
            button;
            b_after_a;
            stop_on_overworld;
            limit_ms = limit_s * ms_per_s;
          }))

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
  else Ok (T.Action.Dialog (Press_button { button; count; wait_ms }))

let mash_button ~where args =
  let* () =
    known_fields_only ~where [ "button"; "duration_ms"; "wait_ms" ] args
  in
  let* button = button_field ~where args in
  let* duration_ms = F.int ~where "duration_ms" args in
  let* wait_ms = int_or ~where ~default:0 "wait_ms" args in
  if duration_ms < 1 then F.error "%sduration_ms must be positive." where
  else if wait_ms < 0 then F.error "%swait_ms must be non-negative." where
  else Ok (T.Action.Dialog (Mash_button { button; duration_ms; wait_ms }))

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
  else Ok (T.Action.Dialog (Mash_until_white_triangle { button; limit_ms }))

(* A plan's [mash_until_prompt]: optional [answers] (non-empty list of cursor
   row offsets, empty by default to stop at the prompt), [settle_ms] (how long
   a box stays without its arrow to be a prompt, 2 s by default) and [limit_ms]
   (60 s by default), waits positive. *)
let default_prompt_settle_ms = 2_000
let default_prompt_limit_ms = 60_000

let prompt_answers ~where args =
  match List.assoc_opt "answers" args with
  | None -> Ok []
  | Some (`List (_ :: _ as items)) ->
      F.map_list
        (function
          | `Int n -> Ok n
          | _ -> F.error "%sanswers must hold integers only." where)
        items
  | Some _ -> F.error "%sanswers must be a non-empty list of integers." where

let mash_until_prompt ~where args =
  let* () =
    known_fields_only ~where [ "answers"; "settle_ms"; "limit_ms" ] args
  in
  let* answers = prompt_answers ~where args in
  let* settle_ms =
    int_or ~where ~default:default_prompt_settle_ms "settle_ms" args
  in
  let* limit_ms =
    int_or ~where ~default:default_prompt_limit_ms "limit_ms" args
  in
  if settle_ms < 1 then F.error "%ssettle_ms must be positive." where
  else if limit_ms < 1 then F.error "%slimit_ms must be positive." where
  else Ok (T.Action.Dialog (Mash_until_prompt { answers; settle_ms; limit_ms }))

(* A plan's [talk_refusing_choice]: optional [wait_for_talk] and
   [pass_on_no_talk] (false by default) and positive [limit_ms] (60 s by
   default). *)
let talk_refusing_choice ~where args =
  let* () =
    known_fields_only ~where
      [ "wait_for_talk"; "pass_on_no_talk"; "limit_ms" ]
      args
  in
  let* wait_for_talk = F.bool_or ~where ~default:false "wait_for_talk" args in
  let* pass_on_no_talk =
    F.bool_or ~where ~default:false "pass_on_no_talk" args
  in
  let* limit_ms =
    int_or ~where ~default:default_prompt_limit_ms "limit_ms" args
  in
  if limit_ms < 1 then F.error "%slimit_ms must be positive." where
  else
    Ok
      (T.Action.Dialog
         (Talk_refusing_choice { wait_for_talk; pass_on_no_talk; limit_ms }))

(* A plan's [pick_place_in_academy]: [place] (["schoolyard"] or ["principal_office"], the
   places with a description template) and optional positive [max_presses]
   (15 by default: the list's 10th row with room for a cursor that
   overshoots). *)
let default_pick_place_in_academy_presses = 15

let academy_place ~where args =
  let* name = F.string ~where "place" args in
  match T.Action.academy_place_of_name name with
  | Some place -> Ok place
  | None ->
      F.error
        "%sunknown place %S (only \"schoolyard\" and \"principal_office\" can \
         be picked)."
        where name

let pick_place_in_academy ~where args =
  let* () = known_fields_only ~where [ "place"; "max_presses" ] args in
  let* place = academy_place ~where args in
  let* max_presses =
    int_or ~where ~default:default_pick_place_in_academy_presses "max_presses"
      args
  in
  if max_presses < 1 then F.error "%smax_presses must be positive." where
  else Ok (T.Action.Menu (Pick_place_in_academy { place; max_presses }))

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
  | Ok route -> Ok (T.Action.Move (Fly { from; to_; zoom; route }))
  | Error e -> F.error "%scannot fly from %s to %s: %s" where from to_ e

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
  | Ok order -> Ok (T.Action.Menu (Mart order))
  | Error e -> F.error "%s%s" where e

(* [box_deposit] and [box_withdraw]: [count] (1 to 6) and optional [box] and
   [row], the transfer zone's default (box 31, row 0) where left out. *)
let box_zone ~where args =
  let module Z = T.Transfer_zone in
  let in_plan = Result.map_error (fun e -> where ^ e) in
  let* () = known_fields_only ~where [ "count"; "box"; "row" ] args in
  let* count = F.int ~where "count" args in
  let* d = in_plan (Z.default ~count) in
  let* box = int_or ~where ~default:d.box "box" args in
  let* row = int_or ~where ~default:d.row "row" args in
  in_plan (Z.make ~box ~row ~count)

let box_event action ~where args = Result.map action (box_zone ~where args)

(* [align_camera]: a far landmark's template (or SV colour reader), area and
   target ({!Engine_plan_format.Landmark_decode}). *)
let camera_landmark ~where args =
  let module L = Engine_plan_format.Landmark_decode in
  let* () = known_fields_only ~where L.fields args in
  let* landmark = L.landmark ~readers:T.landmark_readers ~where args in
  match Camera_aim.check_tolerance T.camera_tap_rate landmark with
  | Ok () -> Ok landmark
  | Error detail -> F.error "%s%s" where detail

let align_camera ~where args =
  Result.map
    (fun landmark -> T.Action.Move (Align_camera { landmark }))
    (camera_landmark ~where args)

let seek_camera ~where args =
  Result.map
    (fun landmark -> T.Action.Move (Seek_camera { landmark }))
    (camera_landmark ~where args)

let action_of_plan ~game:_ = function
  | "opening_movie" -> Some (no_args_action (T.Action.Minigame Opening_movie))
  | "walk" -> Some walk
  | "glide" -> Some Glide_decode.glide
  | "press_button" -> Some press_button
  | "mash_button" -> Some mash_button
  | "mash_until_overworld" -> Some mash_until_overworld
  | "open_menu" -> Some (no_args_action (T.Action.Menu Open_menu))
  | "ensure_overworld" -> Some (no_args_action (T.Action.Menu Ensure_overworld))
  | "dismount" -> Some (no_args_action (T.Action.Move Dismount))
  | "align_camera" -> Some align_camera
  | "seek_camera" -> Some seek_camera
  | "keyframe_pose" -> Some Keyframe_decode.pose
  | "trainer_battle" -> Some Battle_decode.trainer_battle
  | "titan_battle" -> Some Battle_decode.titan_battle
  | "olive_roll" -> Some (no_args_action (T.Action.Minigame Olive_roll))
  | "esp_training" -> Some (no_args_action (T.Action.Minigame Esp_training))
  | "star_barrage" -> Some Barrage_decode.star_barrage
  | "fly" -> Some fly
  (* No args: fly to the flypoint the player stands at, as the fork's walks
     that end at a Pokémon Center prove their end. *)
  | "fly_to_overlapping_flypoint" ->
      Some (no_args_action (T.Action.Move Fly_to_overlapping_flypoint))
  | "mash_until_white_triangle" -> Some mash_until_white_triangle
  | "mash_until_prompt" -> Some mash_until_prompt
  | "talk_refusing_choice" -> Some talk_refusing_choice
  | "mart" -> Some mart
  | "pick_place_in_academy" -> Some pick_place_in_academy
  | "box_deposit" -> Some (box_event (fun z -> T.Action.Menu (Box_deposit z)))
  | "box_withdraw" -> Some (box_event (fun z -> T.Action.Menu (Box_withdraw z)))
  | kind -> Remember_moves_decode.action_of_plan kind

let postconditions_of_plan ~where obj = known_fields_only ~where [] obj
