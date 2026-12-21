open Sv_rules.Walk_args
open Engine_plan_format.Plan_fields
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let mode_of_word ~where name =
  match mode_of_name name with
  | Some mode -> Ok mode
  | None ->
      F.error "%smode must be \"directional\" or \"directional_spam_a\"." where

let mode ~where args =
  let* name = F.string_opt ~where "mode" args in
  F.map_option (mode_of_word ~where) name

let num_of_json = Stick_move_decode.num_of_json
let in_unit = Stick_move_decode.in_unit

let decode_stick ~where = function
  | `List [ a; b ] -> (
      match (num_of_json a, num_of_json b) with
      | Some x, Some y when in_unit x && in_unit y -> Ok (x, y)
      | _ -> F.error "%sstick components must be numbers in [-1, 1]." where)
  | _ -> F.error "%sstick must be [x, y] numbers in [-1, 1]." where

let stick_opt ~where args =
  match List.assoc_opt "stick" args with
  | None -> Ok None
  | Some v -> Result.map Option.some (decode_stick ~where v)

(* The ends by an objective's marker (and a Titan's battle): no mode or
   stick. *)
let marker_until ~where word mode stick =
  match (word, mode, stick) with
  | Some "titan_battle", None, None -> Ok (Some Titan_battle)
  | Some "objective_marker_shown", None, None ->
      Ok (Some Objective_marker_shown)
  | Some "objective_marker_near", None, None -> Ok (Some Objective_marker_near)
  | _ ->
      F.error "%smode and stick do not belong with \"end\": \"%s\"." where
        (Option.value ~default:"" word)

(* The ends through a transition, a door or a load: no mode or stick. *)
let transition_until ~where word mode stick =
  match (word, mode, stick) with
  | Some "enter_door", None, None -> Ok (Some Enter_door)
  | Some "area_change", None, None -> Ok (Some Area_change)
  | _ ->
      F.error "%smode and stick do not belong with \"end\": \"%s\"." where
        (Option.value ~default:"" word)

let build_until ~where word mode stick =
  match (word, mode, stick) with
  | Some "dialog", mode, None ->
      Ok (Some (Dialog (Option.value ~default:Directional mode)))
  | Some "dialog", _, Some _ ->
      F.error "%sstick only belongs with \"end\": \"dialog_race\"." where
  | Some "dialog_race", mode, stick ->
      let mode = Option.value ~default:Directional mode in
      let stick = Option.value ~default:(0., 1.) stick in
      Ok (Some (Dialog_race { mode; stick }))
  | Some "dialog_if_any", None, None -> Ok (Some Dialog_if_any)
  | Some "dialog_if_any", _, _ ->
      F.error "%smode and stick do not belong with \"end\": \"dialog_if_any\"."
        where
  | Some ("enter_door" | "area_change"), _, _ ->
      transition_until ~where word mode stick
  | Some "talk_probe", None, None -> Ok (Some Talk_probe)
  | Some "talk_probe", _, _ ->
      F.error "%smode and stick do not belong with \"end\": \"talk_probe\"."
        where
  | Some "battle", None, None -> Ok (Some Battle)
  | Some "battle", _, _ ->
      F.error "%smode and stick do not belong with \"end\": \"battle\"." where
  | Some "orthworm_in_sight", None, None -> Ok (Some Orthworm_in_sight)
  | Some "orthworm_in_sight", _, _ ->
      F.error
        "%smode and stick do not belong with \"end\": \"orthworm_in_sight\"."
        where
  | ( Some ("titan_battle" | "objective_marker_shown" | "objective_marker_near"),
      _,
      _ ) ->
      marker_until ~where word mode stick
  | Some "gym_icon_door", None, None ->
      Ok (Some (Gym_icon_door { aim_offset_px = (0., 0.) }))
  | Some "gym_icon_door", _, _ ->
      F.error "%smode and stick do not belong with \"end\": \"gym_icon_door\"."
        where
  | Some _, _, _ ->
      F.error
        "%send must be \"dialog\", \"dialog_race\", \"dialog_if_any\", \
         \"enter_door\", \"area_change\", \"talk_probe\", \"battle\", \
         \"orthworm_in_sight\", \"titan_battle\", \"objective_marker_shown\", \
         \"objective_marker_near\", or \"gym_icon_door\"."
        where
  | None, Some _, _ -> F.error "%smode needs an \"end\"." where
  | None, None, Some _ ->
      F.error "%sstick needs \"end\": \"dialog_race\"." where
  | None, None, None -> Ok None

let aim_offset_opt ~where args =
  match List.assoc_opt "aim_offset_px" args with
  | None -> Ok None
  | Some (`List [ a; b ]) -> (
      match (num_of_json a, num_of_json b) with
      | Some x, Some y when Float.is_finite x && Float.is_finite y ->
          Ok (Some (x, y))
      | _ -> F.error "%saim_offset_px must be [dx, dy] numbers." where)
  | Some _ -> F.error "%saim_offset_px must be [dx, dy] numbers." where

(* [aim_offset_px] only with ["gym_icon_door"]. *)
let with_aim ~where aim until =
  match (aim, until) with
  | Some aim_offset_px, Some (Gym_icon_door _) ->
      Ok (Some (Gym_icon_door { aim_offset_px }))
  | Some _, _ ->
      F.error "%saim_offset_px belongs with \"end\": \"gym_icon_door\"." where
  | None, until -> Ok until

(* [end]: ["dialog"], ["dialog_race"], ["dialog_if_any"], ["enter_door"],
   ["area_change"] after [legs] alone, ["talk_probe"],
   ["orthworm_in_sight"], ["gym_icon_door"] (with an optional
   [aim_offset_px]), ["battle"] after a
   [route] alone, or left out for the path alone (a ride or a dash ends in no
   dialog); [mode]: ["directional"], the default, or ["directional_spam_a"],
   only with an [end]. *)
let until ~where args =
  let* word = F.string_opt ~where "end" args in
  let word = if word = Some "keyframe" then None else word in
  let* mode = mode ~where args in
  let* stick = stick_opt ~where args in
  let* aim = aim_offset_opt ~where args in
  let* until = build_until ~where word mode stick in
  with_aim ~where aim until

(* [by]: ["on_foot"], the default, ["ride"], or ["dash"]; ["swim"],
   ["high_jump"], ["glide"] and ["climb"] have no movement yet and are refused.
   Whether the program has unlocked [dash] by then is
   [Sv_autostory_series.Ability_gate]'s check. *)
let travel_of_word ~where name =
  match (travel_of_name name, ability_of_name name) with
  | Some travel, _ -> Ok travel
  | None, Some ability ->
      F.error
        "%sby %S: Koraidon's or Miraidon's %s ability has no movement yet \
         (\"dash\" is the one a walk travels by)."
        where name (ability_name ability)
  | None, None ->
      F.error "%sby must be \"on_foot\" (the default), \"ride\" or \"dash\"."
        where

let travel ~where args =
  let* name = F.string_opt ~where "by" args in
  match name with None -> Ok On_foot | Some name -> travel_of_word ~where name

let has_field key args = List.mem_assoc key args

(* [key]'s stick moves: ["sticks"] (rests between, a dialog stops them) or
   ["timed_sticks"] (back to back, as recorded), the same items. *)
let sticks_path ~where ~key make args =
  if has_field "map" args then
    F.error "%s\"map\" only belongs with \"route\"." where
  else
    match List.assoc_opt key args with
    | Some (`List items) ->
        let+ moves = F.mapi_list (Stick_move_decode.decode ~where) items in
        make moves
    | _ -> F.error "%s%s must be a list of stick moves." where key

(* One path: [legs] ([[heading degrees, walk ms]] each, a compass bearing), a
   [route] on a [map] (an optional [start], [[x, y]], where the walk begins on
   it), [sticks], or [timed_sticks]. *)
let path ~where args =
  let given =
    List.filter
      (fun key -> has_field key args)
      [ "legs"; "route"; "sticks"; "timed_sticks" ]
  in
  match given with
  | [ "legs" ] ->
      if has_field "map" args then
        F.error "%s\"map\" only belongs with \"route\"." where
      else
        let+ legs = Engine_plan_format.Stick_leg_decode.legs ~where args in
        Legs legs
  | [ "route" ] -> Route_path_decode.route_path ~where args
  | [ "sticks" ] -> sticks_path ~where ~key:"sticks" (fun m -> Sticks m) args
  | [ "timed_sticks" ] ->
      sticks_path ~where ~key:"timed_sticks" (fun m -> Timed_sticks m) args
  | [] when has_field "goal" args -> Ok (Timed_sticks [])
  | [] -> F.error "%sneeds a path or a \"goal\"." where
  | _ ->
      F.error
        "%sgive only one of \"legs\", \"route\", \"sticks\", or \
         \"timed_sticks\"."
        where

let is_route = function Route _ -> true | _ -> false
let is_legs = function Legs _ -> true | _ -> false
let is_sticks = function Sticks _ | Timed_sticks _ -> true | _ -> false

(* A walk that may pass with no talk stands on its arrival alone: its route's
   last waypoint is a confirm one, read twice at the pin (Confirm_arrival). *)
let ends_confirmed = function
  | Route { waypoints; _ } -> (
      match List.rev waypoints with w :: _ -> w.confirm | [] -> false)
  | Legs _ | Sticks _ | Timed_sticks _ -> false

(* Only legs have headings to steer to; an area change ends a held leg. *)
let check_steer ~where ~steer ~until path =
  if not steer then Ok ()
  else if not (is_legs path) then F.error "%s\"steer\" needs \"legs\"." where
  else if until = Some Area_change then
    F.error "%s\"steer\" does not go with \"end\": \"area_change\"." where
  else Ok ()

(* Every field a walk may give. *)
let walk_fields =
  String.split_on_char ' '
    "legs route sticks timed_sticks by recenter map start start_unread \
     dash_from_px ride_speed end mode stick aim_offset_px wild_move wild \
     stay_centred steer dodge_pokemon follow arrive_x_px lanes rim no_dialog \
     keyframe keyframe_steer goal corridor"

(* What a walk's travel and end allow together. *)
let check_by_until ~where ~by ~until path =
  match (by, until) with
  (* A ride into a scene that starts by itself on arrival would want an end
     kind for a trigger scene, not a ride that ends in a dialog. *)
  | (Ride | Ride_dash), Some (Dialog _ | Dialog_race _ | Dialog_if_any) ->
      F.error
        "%sa ride does not end in a dialog: ride to the spot, then walk on \
         foot to the talk."
        where
  (* A battle that cannot be fled is walked into on a route alone: its
     closed-loop checks hold the flee back; timed legs and sticks would flee
     it (Walk_args.Battle). *)
  | _, Some Battle when not (is_route path) ->
      F.error "%s\"end\": \"battle\" needs a \"route\"." where
  (* Only timed legs know when they ran out with no fade: a route's and
     sticks' holds are their own (Walk_args.Area_change). *)
  | _, Some Area_change when not (is_legs path) ->
      F.error "%s\"end\": \"area_change\" needs \"legs\"." where
  | _, Some Dialog_if_any when not (ends_confirmed path) ->
      F.error
        "%s\"end\": \"dialog_if_any\" needs a \"route\" whose last waypoint \
         has \"confirm\": true, so a walk with no talk passes on a confirmed \
         arrival."
        where
  (* Stick moves play camera-relative holds; a dash wants a heading. *)
  | Ride_dash, _ when is_sticks path ->
      F.error "%sby \"dash\" needs \"legs\" or a \"route\"." where
  | _ -> Ok ()

let walk ~where args =
  let* () = known_fields_only ~where walk_fields args in
  let* by = travel ~where args in
  let* recenter = F.bool_or ~where ~default:false "recenter" args in
  let* path = path ~where args in
  let* steer = F.bool_or ~where ~default:false "steer" args in
  let* until = until ~where args in
  let* () = check_steer ~where ~steer ~until path in
  let* wild = Move_slots_decode.wild ~where args in
  let* dodge_pokemon =
    Dodge_pokemon_decode.dodge_pokemon ~where args ~wild path
  in
  let* follow = Dodge_pokemon_decode.follow ~where args ~wild path in
  let* arrive_x_px = Dodge_pokemon_decode.arrive_x_px ~where args ~follow in
  let* lanes = Dodge_pokemon_decode.lanes ~where args ~wild path in
  let* rim = Dodge_pokemon_decode.rim ~where args ~lanes in
  let* no_dialog = Dodge_pokemon_decode.no_dialog ~where args ~wild path in
  let* keyframe, keyframe_steer = Keyframe_decode.walk ~where args ~wild path in
  let* goal = Goal_decode.walk_goal ~where args ~wild in
  let* corridor = Dodge_pokemon_decode.corridor ~where args ~wild path in
  let* () = check_by_until ~where ~by ~until path in
  let* () = Route_path_decode.check_ride ~where args ~by path in
  let* () = Route_path_decode.check_steady ~where ~by path in
  let* () = Route_path_decode.check_aim ~where ~by path in
  let+ stay_centred =
    Stay_centred_decode.stay_centred ~where args ~path ~until
  in
  {
    by;
    recenter;
    path;
    until;
    wild;
    stay_centred;
    steer;
    dodge_pokemon;
    follow;
    arrive_x_px;
    lanes;
    rim;
    no_dialog;
    keyframe;
    keyframe_steer;
    goal;
    corridor;
  }
