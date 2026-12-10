open Frlg_readers
module J = Json_field
module M = Menu_input

type config = {
  slots : int list option;
  status_item : string;
  hp_item : string option;
  hp_threshold : float;
  revive_item : string;
}

type heal_action = { slot : int; item : string }

type game_steps = {
  read_party_health : unit -> Party_health.member_health list;
  count_item : string -> int option;
  use_item : item:string -> slot:int -> unit;
  log : string -> unit;
}

let default_status_item = "full-heal"
let default_revive_item = "revive"
let default_hp_threshold = 0.75
let party_menu_row = 1
let health_read_timeout_ms = 2000
let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

let parse_slot ~where i = function
  | `Int n when n >= 1 && n <= 6 -> Ok n
  | _ -> J.error "%sslots[%d] is not a party slot (1..6)" where i

let rec parse_slot_list ~where i acc = function
  | [] -> Ok (Some (List.rev acc))
  | x :: rest ->
      let* n = parse_slot ~where i x in
      parse_slot_list ~where (i + 1) (n :: acc) rest

let read_slots ~where args =
  match J.find "slots" args with
  | None -> Ok None
  | Some (`List items) -> parse_slot_list ~where 0 [] items
  | Some _ -> J.error "%sslots is not a list of party slots" where

let read_threshold ~where args =
  match J.find "hp_threshold" args with
  | None -> Ok default_hp_threshold
  | Some (`Float f) when f > 0. && f <= 1. -> Ok f
  | Some (`Int 1) -> Ok 1.0
  | Some _ -> J.error "%shp_threshold is not a fraction in (0, 1]" where

let of_args ~where args =
  let* slots = read_slots ~where args in
  let* hp_threshold = read_threshold ~where args in
  let* hp_item = J.string_opt ~where "hp_item" args in
  let* revive_item = J.string_opt ~where "revive_item" args in
  let+ status_item = J.string_opt ~where "status_item" args in
  {
    slots;
    status_item = Option.value status_item ~default:default_status_item;
    hp_item;
    hp_threshold;
    revive_item = Option.value revive_item ~default:default_revive_item;
  }

let member_selected (cfg : config) (m : Party_health.member_health) =
  match cfg.slots with None -> true | Some slots -> List.mem m.slot slots

(* A fainted member reads as 0 HP with a status badge (FNT): a status item does
   nothing on it, so it is revived, then topped up with the HP item. *)
let revive_actions (cfg : config) slot =
  { slot; item = cfg.revive_item }
  :: Option.fold ~none:[] ~some:(fun item -> [ { slot; item } ]) cfg.hp_item

let actions_for (cfg : config) (m : Party_health.member_health) =
  if m.hp_ratio = Some 0. then revive_actions cfg m.slot
  else
    let statused = m.status = Some Party_health.Statused in
    let status_act =
      if statused then [ { slot = m.slot; item = cfg.status_item } ] else []
    in
    let full_restored = statused && cfg.status_item = "full-restore" in
    let hp_act =
      match (m.hp_ratio, cfg.hp_item) with
      | Some ratio, Some item when ratio < cfg.hp_threshold && not full_restored
        ->
          [ { slot = m.slot; item } ]
      | _ -> []
    in
    status_act @ hp_act

let plan cfg health =
  List.filter (member_selected cfg) health |> List.concat_map (actions_for cfg)

let describe_member (m : Party_health.member_health) =
  let hp =
    match m.hp_ratio with
    | Some r -> Printf.sprintf "%d%%" (int_of_float (Float.round (r *. 100.)))
    | None -> "?"
  in
  let st =
    match m.status with
    | Some Healthy -> "ok"
    | Some Statused -> "status"
    | None -> "?"
  in
  Printf.sprintf "slot %d: %s %s" m.slot hp st

(* Counts left per item, read once each; [None] when the count did not read. *)
let stock_left steps stock item =
  match List.assoc_opt item !stock with
  | Some left -> left
  | None ->
      let left = steps.count_item item in
      stock := (item, left) :: !stock;
      left

let use_one steps stock { slot; item } =
  match stock_left steps stock item with
  | Some 0 ->
      steps.log
        (Printf.sprintf "Party heal: no %s left; slot %d stays unhealed." item
           slot);
      false
  | left ->
      steps.log (Printf.sprintf "Party heal: using %s on slot %d." item slot);
      steps.use_item ~item ~slot;
      stock := (item, Option.map pred left) :: List.remove_assoc item !stock;
      true

let run steps cfg =
  let health = steps.read_party_health () in
  let summary = String.concat ", " (List.map describe_member health) in
  steps.log ("Party health: " ^ if summary = "" then "unread" else summary);
  let actions = plan cfg health in
  if actions = [] then steps.log "Party heal: no member needs healing.";
  let stock = ref [] in
  List.filter (use_one steps stock) actions

let await_health () =
  let has_health m = Party_health.read_all m <> [] in
  match Effects.await ~timeout_ms:health_read_timeout_ms has_health with
  | Holds m -> Party_health.read_all m
  | Timeout -> []

let read_live_health ~log () =
  Menu_cursor.open_start_menu_row party_menu_row;
  ignore
    (M.await_screen ~code:"no_party" "the party screen" Party_menu.party_menu);
  let health = Effects.with_probes Party_health.probes await_health in
  M.close_to_overworld ~label:"party health" ~log;
  health

let live_game_steps ~log =
  {
    read_party_health = read_live_health ~log;
    count_item = Bag_items.count ~log;
    use_item =
      (fun ~item ~slot -> Party_actions.use ~log ~item ~slot:(Some slot));
    log;
  }

let heal_party ~log cfg =
  ignore (run (live_game_steps ~log) cfg : heal_action list)
