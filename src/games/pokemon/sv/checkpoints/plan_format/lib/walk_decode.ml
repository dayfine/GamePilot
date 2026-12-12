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

let num_of_json = function
  | `Float f -> Some f
  | `Int n -> Some (float_of_int n)
  | _ -> None

let in_unit v = Float.is_finite v && v >= -1. && v <= 1.

let decode_stick ~where = function
  | `List [ a; b ] -> (
      match (num_of_json a, num_of_json b) with
      | Some x, Some y when in_unit x && in_unit y -> Ok (x, y)
      | _ -> F.error "%sstick components must be numbers in [-1, 1]." where)
  | _ -> F.error "%sstick must be [x, y] numbers in [-1, 1]." where

let stick_opt ~where args =
  match List.assoc_opt "stick" args with
  | None -> Ok None
  | Some v ->
      let+ pair = decode_stick ~where v in
      Some pair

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
  | Some "enter_door", None, None -> Ok (Some Enter_door)
  | Some "enter_door", _, _ ->
      F.error "%smode and stick do not belong with \"end\": \"enter_door\"."
        where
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
  | Some "gym_icon_door", None, None ->
      Ok (Some (Gym_icon_door { aim_offset_px = (0., 0.) }))
  | Some "gym_icon_door", _, _ ->
      F.error "%smode and stick do not belong with \"end\": \"gym_icon_door\"."
        where
  | Some _, _, _ ->
      F.error
        "%send must be \"dialog\", \"dialog_race\", \"dialog_if_any\", \
         \"enter_door\", \"talk_probe\", \"battle\", \"orthworm_in_sight\", or \
         \"gym_icon_door\"."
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
   ["talk_probe"],
   ["orthworm_in_sight"], ["gym_icon_door"] (with an optional
   [aim_offset_px]), ["battle"] after a
   [route] alone, or left out for the path alone (a ride or a dash ends in no
   dialog); [mode]: ["directional"], the default, or ["directional_spam_a"],
   only with an [end]. *)
let until ~where args =
  let* word = F.string_opt ~where "end" args in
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

let check_stick_move ~where idx ?(right = (`Int 0, `Int 0)) a b hold_ms =
  match List.map num_of_json [ a; b; fst right; snd right ] with
  | [ Some x; Some y; Some rx; Some ry ]
    when List.for_all in_unit [ x; y; rx; ry ] && hold_ms >= 0 ->
      Ok { x; y; right_stick = (rx, ry); hold_ms; jump = false; click = false }
  | _ ->
      F.error
        "%ssticks[%d] must be [x, y, hold_ms] or [x, y, right x, right y, \
         hold_ms], each tilt in [-1, 1]."
        where idx

let named_stick_move ?(jump = false) ~where idx name hold_ms =
  match stick_of_direction name with
  | Some (x, y) when hold_ms >= 0 ->
      Ok { x; y; right_stick = (0., 0.); hold_ms; jump; click = false }
  | Some _ -> F.error "%ssticks[%d]'s hold_ms must be non-negative." where idx
  | None ->
      F.error
        "%ssticks[%d]: unknown direction %S (expected forward, back, left or \
         right)."
        where idx name

(* The shared [[degrees, ms]] leg ({!Engine_rules.Stick_leg}), tilted as the
   daemon tilts a leg's stick. *)
let leg_stick_move ?(jump = false) ~where idx leg_json =
  let* { angle_deg; walk_ms } =
    Engine_plan_format.Stick_leg_decode.leg ~where idx leg_json
  in
  match Switch.Stick_tilt.toward ~degrees:angle_deg with
  | Ok stick when walk_ms >= 0 ->
      let x, y = (stick :> float * float) in
      Ok { x; y; right_stick = (0., 0.); hold_ms = walk_ms; jump; click = false }
  | Ok _ -> F.error "%ssticks[%d]'s hold_ms must be non-negative." where idx
  | Error e -> F.error "%ssticks[%d]: %s" where idx e

(* One of [sticks]: [[direction, ms]] (["forward"], ["back"], ["left"] or
   ["right"]); [[degrees, ms]], the shared stick leg ({!Engine_rules.Stick_leg})
   camera-relative at full tilt (0 forward, 90 right, -90 left, 180 back);
   either with ["jump"] after, for B held; [[x, y, ms]] for any other tilt;
   or [[x, y, right x, right y, ms]], the right stick too, with ["click"]
   after for the left stick clicked. *)
let decode_stick_move ~where idx = function
  | `List [ (`Int _ | `Float _); `Int _ ] as leg ->
      leg_stick_move ~where idx leg
  | `List [ ((`Int _ | `Float _) as deg); (`Int _ as ms); `String "jump" ] ->
      leg_stick_move ~jump:true ~where idx (`List [ deg; ms ])
  | `List [ `String name; `Int hold_ms ] ->
      named_stick_move ~where idx name hold_ms
  | `List [ `String name; `Int hold_ms; `String "jump" ] ->
      named_stick_move ~jump:true ~where idx name hold_ms
  | `List [ a; b; `Int hold_ms ] -> check_stick_move ~where idx a b hold_ms
  | `List [ a; b; rx; ry; `Int hold_ms ] ->
      check_stick_move ~where idx ~right:(rx, ry) a b hold_ms
  | `List [ a; b; rx; ry; `Int hold_ms; `String "click" ] ->
      Result.map
        (fun m -> { m with click = true })
        (check_stick_move ~where idx ~right:(rx, ry) a b hold_ms)
  | _ ->
      F.error
        "%ssticks[%d] must be [direction, hold_ms], [degrees, hold_ms], either \
         with \"jump\" after, [x, y, hold_ms] or [x, y, right x, right y, \
         hold_ms]."
        where idx

(* [key]'s stick moves: ["sticks"] (rests between, a dialog stops them) or
   ["timed_sticks"] (back to back, as recorded), the same items. *)
let sticks_path ~where ~key make args =
  if has_field "map" args then
    F.error "%s\"map\" only belongs with \"route\"." where
  else
    match List.assoc_opt key args with
    | Some (`List items) ->
        let+ moves = F.mapi_list (decode_stick_move ~where) items in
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
  | [] ->
      F.error "%sneeds \"legs\", \"route\", \"sticks\", or \"timed_sticks\"."
        where
  | _ ->
      F.error
        "%sgive only one of \"legs\", \"route\", \"sticks\", or \
         \"timed_sticks\"."
        where

let is_route = function Route _ -> true | _ -> false
let is_sticks = function Sticks _ | Timed_sticks _ -> true | _ -> false

(* A walk that may pass with no talk stands on its arrival alone: its route's
   last waypoint is a confirm one, read twice at the pin (Confirm_arrival). *)
let ends_confirmed = function
  | Route { waypoints; _ } -> (
      match List.rev waypoints with w :: _ -> w.confirm | [] -> false)
  | Legs _ | Sticks _ | Timed_sticks _ -> false

(* A dash already dashes every move; on foot there is no ride to dash. *)
let check_dash_from ~where args ~by path =
  match by with
  | _ when not (has_field "dash_from_px" args) -> Ok ()
  | On_foot | Ride_dash ->
      F.error "%s\"dash_from_px\" belongs with by \"ride\"." where
  | Ride when not (is_route path) ->
      F.error "%s\"dash_from_px\" needs a \"route\"." where
  | Ride -> Ok ()

(* Every field a walk may give. *)
let walk_fields =
  String.split_on_char ' '
    "legs route sticks timed_sticks by recenter map start start_unread \
     dash_from_px ride_speed end mode stick aim_offset_px wild_move wild"

let walk ~where args =
  let* () = known_fields_only ~where walk_fields args in
  let* by = travel ~where args in
  let* recenter = F.bool_or ~where ~default:false "recenter" args in
  let* path = path ~where args in
  let* until = until ~where args in
  let* wild = Move_slots_decode.wild ~where args in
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
  | _, Some Dialog_if_any when not (ends_confirmed path) ->
      F.error
        "%s\"end\": \"dialog_if_any\" needs a \"route\" whose last waypoint \
         has \"confirm\": true, so a walk with no talk passes on a confirmed \
         arrival."
        where
  (* Stick moves play camera-relative holds; a dash wants a heading. *)
  | Ride_dash, _ when is_sticks path ->
      F.error "%sby \"dash\" needs \"legs\" or a \"route\"." where
  | _ ->
      let* () = check_dash_from ~where args ~by path in
      let+ () = Route_path_decode.check_steady ~where ~by path in
      { by; recenter; path; until; wild }
