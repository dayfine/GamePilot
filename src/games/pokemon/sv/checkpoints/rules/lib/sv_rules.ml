module Pose = Engine_rules.Zone_pose
module Walk_args = Walk_args
module Fly_route = Fly_route
module Barrage_step = Barrage_step
module Move_type = Move_type
module Remember_move = Remember_move
module Mart_order = Mart_order
module Glide = Glide
module Transfer_zone = Transfer_zone

module Action = struct
  type button =
    | A
    | B
    | X
    | Y
    | L
    | R
    | Plus
    | Minus
    | Up
    | Down
    | Left
    | Right

  let all_buttons = [ A; B; X; Y; L; R; Plus; Minus; Up; Down; Left; Right ]

  let button_name = function
    | A -> "A"
    | B -> "B"
    | X -> "X"
    | Y -> "Y"
    | L -> "L"
    | R -> "R"
    | Plus -> "Plus"
    | Minus -> "Minus"
    | Up -> "Up"
    | Down -> "Down"
    | Left -> "Left"
    | Right -> "Right"

  let button_of_name name =
    List.find_opt (fun b -> button_name b = name) all_buttons

  type map_zoom = Keep_zoom | Zoom_in | Zoom_out

  let zoom_name = function
    | Keep_zoom -> "keep"
    | Zoom_in -> "in"
    | Zoom_out -> "out"

  type titan_end = Closing_dialog | Overworld

  let titan_end_name = function
    | Closing_dialog -> "dialog"
    | Overworld -> "overworld"

  let titan_end_of_name name =
    List.find_opt
      (fun e -> titan_end_name e = name)
      [ Closing_dialog; Overworld ]

  let move_slot_count = 4
  let default_move_slots = [ 0; 2; 3; 1 ]

  let moves_note moves =
    if moves = default_move_slots then []
    else [ "moves " ^ String.concat " " (List.map string_of_int moves) ]

  (* The older single rule keeps its old name, "heal x3". *)
  let heal_note (r : Heal_policy.Heal_rule.t) =
    match r with
    | {
     item = Row 0;
     trigger = Hp_yellow;
     max_uses;
     stock = None;
     hp_below = None;
    } ->
        Printf.sprintf "heal x%d" max_uses
    | r -> "heal " ^ Heal_policy.Heal_rule.to_string r

  let partner_moves_note = function
    | None -> []
    | Some moves ->
        [ "partner moves " ^ String.concat " " (List.map string_of_int moves) ]

  let trainer_battle_name ~heal ~partner_heal ~terastallize ~moves
      ~partner_moves =
    let notes =
      List.map heal_note heal
      @ List.map (fun r -> "partner " ^ heal_note r) partner_heal
      @ (if terastallize then [ "tera" ] else [])
      @ moves_note moves
      @ partner_moves_note partner_moves
    in
    match notes with
    | [] -> "trainer_battle"
    | notes -> Printf.sprintf "trainer_battle (%s)" (String.concat ", " notes)

  type academy_place = Schoolyard | Principal_office

  let academy_place_name = function
    | Schoolyard -> "schoolyard"
    | Principal_office -> "principal_office"

  let academy_place_of_name name =
    List.find_opt
      (fun p -> academy_place_name p = name)
      [ Schoolyard; Principal_office ]

  type party_slot = { slot : int; moves : Move_type.t list }

  let party_slot_to_string { slot; moves } =
    Printf.sprintf "slot %d: %s" slot
      (String.concat ", " (List.map Move_type.name moves))

  type t =
    | Opening_movie
    | Walk of Walk_args.t
    | Glide of Glide.t
    | Press_button of { button : button; count : int; wait_ms : int }
    | Mash_button of { button : button; duration_ms : int; wait_ms : int }
    | Mash_until_overworld of {
        button : button;
        b_after_a : bool;
        stop_on_overworld : bool;
      }
    | Open_menu
    | Ensure_overworld
    | Dismount
    | Trainer_battle of {
        heal : Heal_policy.Heal_rule.t list;
        partner_heal : Heal_policy.Heal_rule.t list;
        terastallize : bool;
        confirm_intro : bool;
        end_on_dialog : bool;
        event_timeout_s : int;
        double : bool;
        moves : int list;
        partner_moves : int list option;
      }
    | Titan_battle of {
        phases : int;
        ends : titan_end;
        double_phases : int list;
        unlocks : Walk_args.ability list;
        moves : int list;
      }
    | Olive_roll
    | Esp_training
    | Star_barrage of {
        steps : Barrage_step.t list;
        lets_go_wait_ms : int;
        end_wait_ms : int;
      }
    | Fly of {
        from : string;
        to_ : string;
        zoom : map_zoom;
        route : Fly_route.t;
      }
    | Fly_to_overlapping_flypoint
    | Remember_moves of { member : int; moves : Remember_move.t list }
    | Lead_with of { moves : Move_type.t list }
    | Party_check of { slots : party_slot list }
    | Align_camera of { landmark : Camera_aim.landmark; absent : bool }
    | Mash_until_white_triangle of { button : button; limit_ms : int }
    | Mash_until_prompt of { settle_ms : int; limit_ms : int }
    | Talk_refusing_choice of {
        wait_for_talk : bool;
        pass_on_no_talk : bool;
        limit_ms : int;
      }
    | Mart of Mart_order.t
    | Box_deposit of Transfer_zone.t
    | Box_withdraw of Transfer_zone.t
    | Pick_place_in_academy of { place : academy_place; max_presses : int }

  let list_text label words =
    match words with
    | [] -> ""
    | ws -> ", " ^ label ^ ": " ^ String.concat " " ws

  let titan_text ~phases ~ends ~double_phases ~unlocks ~moves =
    Printf.sprintf "titan_battle (%d phase%s, to the %s%s%s%s)" phases
      (if phases = 1 then "" else "s")
      (titan_end_name ends)
      (list_text "doubles" (List.map string_of_int double_phases))
      (list_text "unlocks" (List.map Walk_args.ability_name unlocks))
      (String.concat "" (List.map (( ^ ) ", ") (moves_note moves)))

  let mash_until_overworld_text ~button ~b_after_a ~stop_on_overworld =
    String.concat " "
      ([ "mash_until_overworld" ]
      @ (if button = A then [] else [ button_name button ])
      @ (if b_after_a then [ "b_after_a" ] else [])
      @ if stop_on_overworld then [ "stop_on_overworld" ] else [])

  let star_barrage_text ~steps ~lets_go_wait_ms ~end_wait_ms =
    Printf.sprintf "star_barrage (%s; wait %dms, end %dms)"
      (String.concat ", " (List.map Barrage_step.to_string steps))
      lets_go_wait_ms end_wait_ms

  let box_text action (zone : Transfer_zone.t) =
    Printf.sprintf "%s (%s, %d slots)"
      (match action with Box_deposit _ -> "box_deposit" | _ -> "box_withdraw")
      (Transfer_zone.to_string zone)
      zone.count

  let talk_refusing_choice_text ~wait_for_talk ~pass_on_no_talk ~limit_ms =
    Printf.sprintf
      "talk_refusing_choice (wait_for_talk %b, pass_on_no_talk %b, limit %dms)"
      wait_for_talk pass_on_no_talk limit_ms

  let align_camera_text (landmark : Camera_aim.landmark) =
    Printf.sprintf "align_camera (%s at x %d)" landmark.template
      landmark.target_x

  let pick_place_in_academy_text place max_presses =
    Printf.sprintf "pick_place_in_academy %s (at most %d Downs)"
      (academy_place_name place) max_presses

  let to_string = function
    | Opening_movie -> "opening_movie"
    | Walk walk -> Walk_args.to_string walk
    | Glide glide -> Glide.to_string glide
    | Press_button { button; count; wait_ms } ->
        Printf.sprintf "press_button %s x%d (wait %dms)" (button_name button)
          count wait_ms
    | Mash_button { button; duration_ms; wait_ms } ->
        Printf.sprintf "mash_button %s %dms (wait %dms)" (button_name button)
          duration_ms wait_ms
    | Mash_until_overworld { button; b_after_a; stop_on_overworld } ->
        mash_until_overworld_text ~button ~b_after_a ~stop_on_overworld
    | Mash_until_prompt { settle_ms; limit_ms } ->
        Printf.sprintf "mash_until_prompt (settle %dms, limit %dms)" settle_ms
          limit_ms
    | Talk_refusing_choice { wait_for_talk; pass_on_no_talk; limit_ms } ->
        talk_refusing_choice_text ~wait_for_talk ~pass_on_no_talk ~limit_ms
    | Open_menu -> "open_menu"
    | Ensure_overworld -> "ensure_overworld"
    | Dismount -> "dismount"
    | Trainer_battle
        { heal; partner_heal; terastallize; moves; partner_moves; _ } ->
        trainer_battle_name ~heal ~partner_heal ~terastallize ~moves
          ~partner_moves
    | Titan_battle { phases; ends; double_phases; unlocks; moves } ->
        titan_text ~phases ~ends ~double_phases ~unlocks ~moves
    | Olive_roll -> "olive_roll"
    | Esp_training -> "esp_training"
    | Star_barrage { steps; lets_go_wait_ms; end_wait_ms } ->
        star_barrage_text ~steps ~lets_go_wait_ms ~end_wait_ms
    | Fly { from; to_; zoom; route } ->
        Printf.sprintf "fly %s -> %s (zoom %s, %s)" from to_ (zoom_name zoom)
          (Fly_route.to_string route)
    | Fly_to_overlapping_flypoint -> "fly_to_overlapping_flypoint"
    | Remember_moves { member; moves } ->
        Printf.sprintf "remember_moves (member %d: %s)" member
          (String.concat ", " (List.map Remember_move.to_string moves))
    | Lead_with { moves } ->
        Printf.sprintf "lead_with (moves %s)"
          (String.concat ", " (List.map Move_type.name moves))
    | Party_check { slots } ->
        Printf.sprintf "party_check (%s)"
          (String.concat "; " (List.map party_slot_to_string slots))
    | Align_camera { landmark; absent } ->
        (if absent then "no " else "") ^ align_camera_text landmark
    | Mash_until_white_triangle { button; limit_ms } ->
        Printf.sprintf "mash_until_white_triangle %s (limit %dms)"
          (button_name button) limit_ms
    | Mart order -> Mart_order.to_string order
    | (Box_deposit zone | Box_withdraw zone) as a -> box_text a zone
    | Pick_place_in_academy { place; max_presses } ->
        pick_place_in_academy_text place max_presses
end

module Postconditions = struct
  type t = unit
  type reads = unit

  let check () () = []
  let to_lines () = []
end

(* The camera turns in whole game frames, each moving a far scene 68-75 px: a
   30 ms tap turns 0 or 1 frame, 50 ms 1 or 2, 80 ms 2, 120 ms 3, 200 ms 6. *)
let camera_tap_rate : Camera_aim.tap_rate =
  {
    ms_per_hundred_px = 45;
    min_tap_ms = 40;
    max_tap_ms = 250;
    min_tap_px = 70;
    right_moves_scene_left = true;
  }

let ends_at _ = None
let position () = None
let end_place () = None

(* No action here is known not to make a promise of a change: each is
   checked unless every event was skipped. *)
let can_change (_ : Action.t Engine_rules.Event_action.t)
    (_ : Engine_postcondition.Postcondition.result) =
  true
