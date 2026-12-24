type summary = {
  menus : int;
  send_ins : int;
  refusals : int;
  switches_refused : int;
  prompts : int;
  learned : string list;
  heals : int;
}

type outcome = Over of summary | Failed of { why : string; summary : summary }

let party_slots = 6

let default_party =
  List.init party_slots (fun i : Level_up.member ->
      { slot = i + 1; species = ""; nickname = None })

(* Where the script stands. *)
type 'pocket progress = {
  opening : 'pocket Battle_script.command list;
  fallback : Battle_script.fallback;
  send_ins : Battle_script.send_in list;
  switch_refused : Battle_script.fallback option;
  refused : int list;  (** move slots the game turned down *)
  heal : 'pocket Battle_script.heal option;
  level_up : Level_up.session;
  summary : summary;
}

(* The answer to an event: go on from [progress], or stop. *)
type 'pocket next = Continue of 'pocket progress | Stop of outcome

let fail p fmt =
  Printf.ksprintf (fun why -> Stop (Failed { why; summary = p.summary })) fmt

let move_failed p ~slot : Battle.move_result -> 'pocket next = function
  | Chosen -> Continue p
  | Refused -> fail p "move %d was refused" slot
  | Blocked -> fail p "move %d was blocked (Taunt)" slot
  | Other_move name -> fail p "move slot %d holds %s" slot name
  | Not_done why -> fail p "move %d: %s" slot why

(* The game turned the switch down: the script's fallback for that from here,
   or the end. *)
let switch_refused p ~slot =
  match p.switch_refused with
  | None -> fail p "the switch to slot %d was refused" slot
  | Some fallback ->
      let s = p.summary in
      let summary = { s with switches_refused = s.switches_refused + 1 } in
      Continue { p with opening = []; fallback; summary }

let command (game_steps : 'pocket Battle.game_steps) p :
    'pocket Battle_script.command -> 'pocket next = function
  | Move { slot; target; name } ->
      move_failed p ~slot (game_steps.use_move ~slot ~target ~expect:name)
  | Switch slot ->
      if game_steps.switch_to ~slot then Continue p else switch_refused p ~slot
  | Item item ->
      if game_steps.use_item item then Continue { p with refused = [] }
      else fail p "the item in row %d was not used" item.row
  | Run ->
      game_steps.run ();
      Continue p

let use_attack (game_steps : 'pocket Battle.game_steps) p ~slot ~target =
  match game_steps.use_move ~slot ~target ~expect:None with
  | Refused | Blocked ->
      let summary = { p.summary with refusals = p.summary.refusals + 1 } in
      Continue { p with refused = slot :: p.refused; summary }
  | result -> move_failed p ~slot result

let backup_in p ~best_of ~target (b : Battle_script.backup) rest =
  let fallback =
    if best_of then
      Battle_script.Best_of { slots = b.move_slots; target; backups = rest }
    else Battle_script.Attack { slots = b.move_slots; target; backups = rest }
  in
  Continue { p with fallback; refused = [] }

let count_switch_refused p =
  let s = p.summary in
  { p with summary = { s with switches_refused = s.switches_refused + 1 } }

(* Every attack slot refused: the first backup whose switch the game takes
   comes in with its own slots, none refused yet. *)
let rec switch_backup (game_steps : 'pocket Battle.game_steps) p ~best_of
    ~target = function
  | [] -> fail p "every attack slot was refused"
  | (b : Battle_script.backup) :: rest ->
      if game_steps.switch_to ~slot:b.slot then
        backup_in p ~best_of ~target b rest
      else
        switch_backup game_steps (count_switch_refused p) ~best_of ~target rest

let attack (game_steps : 'pocket Battle.game_steps) p ~slots ~target ~backups =
  let slots =
    if p.summary.send_ins = 0 then
      Option.value (game_steps.choose_slots ()) ~default:slots
    else slots
  in
  match List.find_opt (fun s -> not (List.mem s p.refused)) slots with
  | None -> switch_backup game_steps p ~best_of:false ~target backups
  | Some slot -> use_attack game_steps p ~slot ~target

let best_of ~read_effectiveness (game_steps : 'pocket Battle.game_steps) p
    ~slots ~target ~backups =
  let has_remaining = List.exists (fun s -> not (List.mem s p.refused)) slots in
  if not has_remaining then
    switch_backup game_steps p ~best_of:true ~target backups
  else
    let effectiveness = read_effectiveness () in
    match Move_choice.choose ~excluded:p.refused ~effectiveness slots with
    | None -> switch_backup game_steps p ~best_of:true ~target backups
    | Some slot -> use_attack game_steps p ~slot ~target

let fallback ~read_effectiveness (game_steps : 'pocket Battle.game_steps) p :
    Battle_script.fallback -> 'pocket next = function
  | Stop -> fail p "an action menu after the script's last command"
  | Flee ->
      game_steps.run ();
      Continue p
  | Attack { slots; target; backups } ->
      attack game_steps p ~slots ~target ~backups
  | Best_of { slots; target; backups } ->
      best_of ~read_effectiveness game_steps p ~slots ~target ~backups

let count_menu p =
  { p with summary = { p.summary with menus = p.summary.menus + 1 } }

let next_command ~log ~read_effectiveness game_steps p =
  match p.opening with
  | c :: rest ->
      log
        (Printf.sprintf "menu %d: %s" p.summary.menus
           (Battle_script.describe_command c));
      command game_steps { p with opening = rest } c
  | [] ->
      log (Printf.sprintf "menu %d: fallback" p.summary.menus);
      fallback ~read_effectiveness game_steps p p.fallback

let try_heal ~log ~read_effectiveness (game_steps : 'pocket Battle.game_steps) p
    (h : 'pocket Battle_script.heal) =
  if p.summary.heals < h.max_uses && game_steps.active_hp_low () then (
    log
      (Printf.sprintf "menu %d: heal (%s)" p.summary.menus
         (Battle_script.describe_command (Item h.item)));
    if game_steps.use_item h.item then
      let summary = { p.summary with heals = p.summary.heals + 1 } in
      Continue { p with refused = []; summary }
    else (
      log
        (Printf.sprintf "menu %d: heal item unavailable; falling through"
           p.summary.menus);
      (* Asked again: the game steps stop asking for a status cure they found
         missing, and that must not end the HP heals after it. *)
      let heal = if game_steps.active_hp_low () then None else p.heal in
      next_command ~log ~read_effectiveness game_steps { p with heal }))
  else next_command ~log ~read_effectiveness game_steps p

let maybe_heal ~log ~read_effectiveness game_steps p =
  match p.heal with
  | None -> next_command ~log ~read_effectiveness game_steps p
  | Some h -> try_heal ~log ~read_effectiveness game_steps p h

let action_menu ~log ~read_effectiveness game_steps
    (script : 'pocket Battle_script.t) p =
  let p = count_menu p in
  if p.summary.menus > script.max_menus then
    fail p "more than %d action menus" script.max_menus
  else maybe_heal ~log ~read_effectiveness game_steps p

(* The member sent in: the opening is over, the fallback may change. *)
let sent_in p (s : Battle_script.send_in) rest =
  let summary = { p.summary with send_ins = p.summary.send_ins + 1 } in
  let fallback = Option.value s.then_ ~default:p.fallback in
  Continue { p with opening = []; send_ins = rest; fallback; summary }

let switch_in (game_steps : 'pocket Battle.game_steps) p =
  match p.send_ins with
  | [] -> fail p "a member fainted and the script sends in no more"
  | s :: rest ->
      if game_steps.send_in ~slot:s.slot then sent_in p s rest
      else fail p "slot %d could not be sent in" s.slot

let prompted p =
  { p with summary = { p.summary with prompts = p.summary.prompts + 1 } }

let learned_names outcomes =
  List.concat_map
    (fun (o : Level_up.outcome) ->
      List.map (fun (r : Level_up_policy.move_rule) -> r.learn) o.learned)
    outcomes

let run_level_up p =
  match Level_up.step_until_back p.level_up with
  | Error why -> fail p "level up: %s" why
  | Ok () ->
      let learned = List.rev (learned_names (Level_up.outcomes p.level_up)) in
      Continue { p with summary = { p.summary with learned } }

let answer ~log ~read_effectiveness (game_steps : 'pocket Battle.game_steps)
    (script : 'pocket Battle_script.t) p event =
  log ("event: " ^ Battle.event_name event);
  match (event : Battle.event) with
  | Battle_over -> Stop (Over p.summary)
  | Timed_out -> fail p "no battle event within %d ms" script.event_timeout_ms
  | Stalled why -> fail p "stalled: %s" why
  | Action_menu -> action_menu ~log ~read_effectiveness game_steps script p
  | Switch_in -> switch_in game_steps p
  | Level_up | Move_learn | Evolution -> run_level_up (prompted p)
  | Switch_offer ->
      game_steps.answer_use_next false;
      Continue (prompted p)
  | Use_next ->
      game_steps.answer_use_next script.use_next;
      Continue (prompted p)

let empty_summary =
  {
    menus = 0;
    send_ins = 0;
    refusals = 0;
    switches_refused = 0;
    prompts = 0;
    learned = [];
    heals = 0;
  }

let run_from ~log ~read_effectiveness (game_steps : 'pocket Battle.game_steps)
    (script : 'pocket Battle_script.t) level_up =
  let rec loop p =
    let event = game_steps.next_event ~timeout_ms:script.event_timeout_ms in
    match answer ~log ~read_effectiveness game_steps script p event with
    | Continue p -> loop p
    | Stop outcome -> outcome
  in
  loop
    {
      opening = script.opening;
      fallback = script.fallback;
      send_ins = script.send_ins;
      switch_refused = script.switch_refused;
      refused = [];
      heal = script.heal;
      level_up;
      summary = empty_summary;
    }

let no_effectiveness () _ = Move_choice.Unknown

let run ?(log = ignore) ?(read_effectiveness = no_effectiveness)
    (game_steps : 'pocket Battle.game_steps) (script : 'pocket Battle_script.t)
    =
  match
    Level_up.start game_steps.level_up script.level_up ~members:default_party
  with
  | Error why -> Failed { why; summary = empty_summary }
  | Ok level_up -> run_from ~log ~read_effectiveness game_steps script level_up

let describe_summary s =
  Printf.sprintf "%d menus, %d send-ins, %d refused, %d prompts%s%s%s" s.menus
    s.send_ins s.refusals s.prompts
    (match s.learned with
    | [] -> ""
    | moves -> ", learned " ^ String.concat " " (List.rev moves))
    (if s.switches_refused = 0 then ""
     else Printf.sprintf ", %d switch refused" s.switches_refused)
    (if s.heals = 0 then "" else Printf.sprintf ", %d heals" s.heals)

let describe = function
  | Over s -> "over (" ^ describe_summary s ^ ")"
  | Failed { why; summary } ->
      Printf.sprintf "failed: %s (%s)" why (describe_summary summary)
