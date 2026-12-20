let never_chosen =
  [
    "false-swipe";
    "explosion";
    "dream-eater";
    "snore";
    "spit-up";
    "fake-out";
    "counter";
    "mirror-coat";
    "bide";
  ]

let damaging (m : Move_powers.move) =
  m.power > 0 && not (List.mem m.effect_name never_chosen)

type member = { slot : int; moves : string list }
type attacker = { slot : int; move_slots : int list }
type plan = { lead : int list; backups : attacker list }

let two_turn_moves =
  [
    "dig";
    "fly";
    "dive";
    "bounce";
    "solar-beam";
    "sky-attack";
    "razor-wind";
    "skull-bash";
  ]

let is_two_turn slug = List.mem slug two_turn_moves

let effective_power slug (m : Move_powers.move) =
  if is_two_turn slug then m.power / 2 else m.power

(* (effective power, move slot) of each damaging move. *)
let damaging_moves table moves =
  List.filter_map
    (fun (i, slug) ->
      match Move_powers.find table slug with
      | Some m when damaging m -> Some (effective_power slug m, i)
      | Some _ | None -> None)
    (List.mapi (fun i slug -> (i, slug)) moves)

(* Strongest first; equal powers in slot order. *)
let strongest_first moves =
  List.stable_sort (fun (a, _) (b, _) -> compare b a) moves

let best_power = function (power, _) :: _ -> power | [] -> 0

let attacker table (m : member) =
  match strongest_first (damaging_moves table m.moves) with
  | [] -> None
  | moves ->
      Some (best_power moves, { slot = m.slot; move_slots = List.map snd moves })

let describe_member (m : member) =
  Printf.sprintf "slot %d: %s" m.slot
    (match m.moves with [] -> "no moves read" | ms -> String.concat ", " ms)

let no_damage members =
  Printf.sprintf "no party member knows a damaging move (%s)"
    (String.concat "; " (List.map describe_member members))

let backups table members =
  List.filter_map (attacker table) members
  |> List.stable_sort (fun (a, _) (b, _) -> compare b a)
  |> List.map snd

(* The slots (from 0) of the moves the table lists that deal no damage, in
   slot order: Leech Seed, Growl. *)
let status_moves table moves =
  List.filter_map
    (fun (i, slug) ->
      match Move_powers.find table slug with
      | Some m when not (damaging m) -> Some i
      | Some _ | None -> None)
    (List.mapi (fun i slug -> (i, slug)) moves)

let choose table members =
  let lead, others = List.partition (fun (m : member) -> m.slot = 1) members in
  let lead_moves = match lead with m :: _ -> m.moves | [] -> [] in
  let damaging =
    List.map snd (strongest_first (damaging_moves table lead_moves))
  in
  match (damaging, backups table others) with
  | [], [] -> Error (no_damage members)
  | lead, (_ :: _ as backups) -> Ok { lead; backups }
  | lead, [] -> Ok { lead = lead @ status_moves table lead_moves; backups = [] }

(* GamePilot's own: a trainer battle on a walk fought by a strong member while
   a catcher leads for wild encounters. *)
let led_by slot plan =
  let is_battler (a : attacker) = a.slot = slot in
  match List.partition is_battler plan.backups with
  | _ when slot = 1 -> Ok plan
  | battler :: _, others -> Ok { lead = []; backups = battler :: others }
  | [], _ -> Error (Printf.sprintf "slot %d knows no damaging move" slot)
