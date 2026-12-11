module BS = Pokemon_battle.Battle_script
module SB = Pokemon_battle.Scripted_battle

let default_max_menus = 60
let default_event_timeout_ms = 240_000
let default_send_ins = List.init 5 (fun i -> { BS.slot = i + 1; then_ = None })

let make_script ?heal ~event_timeout_ms ~moves () : unit BS.t =
  BS.make ~send_ins:default_send_ins ?heal
    ~level_up:Battle_level_up_steps.policy ~max_menus:default_max_menus
    ~event_timeout_ms
    (Attack { slots = moves; target = Default; backups = [] })

let script ~moves =
  make_script ~event_timeout_ms:default_event_timeout_ms ~moves ()

(* The shared script heals with one item; which rule heals, and its row, is
   {!Heal_policy.Heal_tally}'s, through the game steps below. *)
let heal_item : unit Pokemon_battle.Battle.item =
  { pocket = (); row = 0; on_slot = Some 0 }

(* A rule whose item could not be used is tried again at the next menu, and
   dropped at its [max_failed_uses]th failure: a Use box the game did not open
   once (a dropped A) does not end the rule, an item truly missing does. *)
let max_failed_uses = 2

(* The shared script counts every report as a heal, a failed use too: it
   heals the rules' uses and each rule's failures. *)
let script_for ~heal ~event_timeout_ms ~moves =
  match Heal_policy.Heal_tally.(total_uses (make heal)) with
  | 0 -> make_script ~event_timeout_ms ~moves ()
  | uses ->
      let max_uses = uses + (max_failed_uses * List.length heal) in
      make_script
        ~heal:{ BS.item = heal_item; max_uses }
        ~event_timeout_ms ~moves ()

(* How the Bag uses an item: by its row, or by its kind. *)
type bag = {
  use_item : unit Pokemon_battle.Battle.item -> bool;
  use_kind : on_slot:int option -> Heal_policy.Heal_rule.item_kind -> bool;
}

(* The heal-loop guards ({!Heal_policy.Heal_guard}) on HP rule [i], in the
   bar's lit share (full = 1). With no share read (an [Hp_yellow] rule fires on
   the bar's tip alone) the HP is unknown, so the hit-over-heal guard is skipped
   and only the two-heals-in-a-row guard can hold the heal back. *)
let guard ~history ~rules ~hp_fraction i =
  let module G = Heal_policy.Heal_guard in
  let view hp = Heal_policy.Hit_history.view history ~rule:i ~hp ~max_hp:1. in
  if not (G.applies_to rules.(i)) then G.Heal "not an HP rule"
  else
    match hp_fraction with
    | Some hp -> G.decide (view hp)
    | None -> (
        match G.decide { (view 1.) with last_hit = None } with
        | Heal _ -> Heal "HP bar not read"
        | Attack _ as attack -> attack)

(* Rule [i] if the guards let it heal; else [None], logged. *)
let guarded ~log ~history ~rules ~hp_fraction heals i =
  match guard ~history ~rules ~hp_fraction i with
  | Heal _ -> Some i
  | Attack why ->
      log
        (Printf.sprintf "SV battle: heal rule %s held back: %s"
           (Heal_policy.Heal_tally.describe heals i)
           why);
      None

(* The rule whose trigger the latest frame shows and that the guards let heal,
   if any: a rule the guards turn down is passed over for this menu only. *)
let rule_due ~log ~history ~rules ~hp_fraction heals =
  let reads f = Option.fold ~none:false ~some:f (Battle_press.read_frame ()) in
  let poisoned = reads Sv_readers.Battle_status.poisoned
  and hp_low = reads Sv_readers.Battle_hp.is_low in
  let rec first heals =
    Option.bind
      (Heal_policy.Heal_tally.pick ?hp_fraction heals ~poisoned ~hp_low)
      (fun i ->
        match guarded ~log ~history ~rules ~hp_fraction heals i with
        | Some i -> Some i
        | None -> first (Heal_policy.Heal_tally.drop heals i))
  in
  first heals

(* Rule [i]'s item: its row now, or the Bag's best item of its kind
   ({!Battle_bag_use.use_kind}); the rule counts the heal when the Bag used
   it. An item the Bag could not use (or no item of the kind) fails that rule
   alone, and the step reports a heal anyway: the shared script would
   otherwise drop every rule. The Bag is backed out of to the action menu,
   where the next menu reads the rules again: a failed rule is tried there,
   until its [max_failed_uses]th failure drops it. *)
let use_rule_item ~log ~state ~(bag : bag)
    (item : unit Pokemon_battle.Battle.item) i =
  let rule = Heal_policy.Heal_tally.describe !state i in
  match Heal_policy.Heal_tally.item !state i with
  | Row row ->
      log (Printf.sprintf "SV battle: heal rule %s, Medicine row %d" rule row);
      bag.use_item { item with row }
  | Kind kind ->
      log (Printf.sprintf "SV battle: heal rule %s" rule);
      bag.use_kind ~on_slot:item.on_slot kind

let failed_use ~log ~state ~failures i =
  let n = 1 + Option.value ~default:0 (List.assoc_opt i !failures) in
  failures := (i, n) :: List.remove_assoc i !failures;
  let rule = Heal_policy.Heal_tally.describe !state i in
  if n < max_failed_uses then
    log
      (Printf.sprintf
         "SV battle: heal rule %s failed (%d of %d); tried again at the next \
          menu"
         rule n max_failed_uses)
  else (
    log
      (Printf.sprintf
         "SV battle: heal rule %s dropped after %d failed uses; the other \
          rules stay"
         rule n);
    state := Heal_policy.Heal_tally.drop !state i)

(* A rule's item used is the lead's turn ([on_used]); one not used is not
   ({!failed_use}). *)
let use_rule ~log ~state ~failures ~history ~bag ~on_used item i =
  if use_rule_item ~log ~state ~bag item i then (
    state := Heal_policy.Heal_tally.used !state i;
    history := Heal_policy.Hit_history.acted !history (Heal i);
    on_used ())
  else failed_use ~log ~state ~failures i;
  true

(* The lead's turns for the guards ({!Heal_policy.Hit_history}): each action
   menu measures the turn before it; a move chosen, a rule's item used and a
   new battler out are what the lead did. *)
let track_turns ~history ~partner
    (steps : unit Pokemon_battle.Battle.game_steps) =
  let note f = history := f !history in
  let use_move ~slot ~target ~expect =
    let lead = not (partner ()) in
    let result = steps.use_move ~slot ~target ~expect in
    if lead && result = Pokemon_battle.Battle.Chosen then
      note (fun h -> Heal_policy.Hit_history.acted h Attack);
    result
  in
  let changed ok =
    if ok then note Heal_policy.Hit_history.lead_changed;
    ok
  in
  let switch_to ~slot = changed (steps.switch_to ~slot) in
  let send_in ~slot = changed (steps.send_in ~slot) in
  { steps with use_move; switch_to; send_in }

(* The partner's menu in a double ({!Double_turn}): the lead's rules read the
   left card only, so none is due there and the guards' turns skip it; the
   partner's own heal is {!Partner_heal}'s, by the battle's [partner_heal]. *)
let partner_menu ~log () =
  log "SV battle: the partner's menu: no heal by the lead's rules";
  false

(* The battle's game steps with SV's healing rules: at the lead's action menu
   (the left battler's in a double) the first rule whose trigger the frame
   shows and that the heal-loop guards let heal is kept, and the Bag uses its
   item on the lead. *)
let with_heal_rules ~log ~heal ~use_kind ~double ~turn
    (steps : unit Pokemon_battle.Battle.game_steps) =
  let rules = Array.of_list heal in
  let state = ref (Heal_policy.Heal_tally.make heal)
  and pending = ref None
  and failures = ref []
  and history = ref Heal_policy.Hit_history.start in
  let partner () = double && Double_turn.position turn = Double_turn.Partner in
  let active_hp_low () =
    if partner () then partner_menu ~log ()
    else
      let hp_fraction = Settled_hp_bar.read () in
      history := Heal_policy.Hit_history.menu !history ~hp:hp_fraction;
      pending := rule_due ~log ~history:!history ~rules ~hp_fraction !state;
      Option.is_some !pending
  in
  let bag = { use_item = steps.use_item; use_kind } in
  let on_used () = if double then Double_turn.acted_then_watch turn in
  let use_item item =
    let due = !pending in
    pending := None;
    match due with
    | None -> steps.use_item item
    | Some i -> use_rule ~log ~state ~failures ~history ~bag ~on_used item i
  in
  track_turns ~history ~partner { steps with active_hp_low; use_item }

(* A kind rule's item, found by the Bag's icons; with no icons read from the
   repo, no item of any kind. *)
let use_kind ~check_target ~log ~picture ~bag_icons ~on_slot kind =
  match bag_icons with
  | Some icons ->
      Battle_bag_use.use_kind ~check_target ~log ~picture ~icons ~on_slot kind
  | None ->
      log "SV battle: no Bag icons loaded: a heal by kind cannot find its item";
      false

let finish ~log = function
  | SB.Over summary ->
      log ("SV trainer battle: " ^ SB.describe (SB.Over summary));
      Ok ()
  | SB.Failed { why; summary } ->
      Error
        (Printf.sprintf "SV trainer battle: %s"
           (SB.describe (SB.Failed { why; summary })))

(* A wild battle met instead of the trainer's (a walk can take a wild
   battle's opening for the trainer's talk): its ball button at an action menu
   ({!Sv_readers.Wild_ball_button}) marks the battle wild. The battle is
   fought to its end as any other, then the event fails, so the checkpoint
   never saves without the trainer. GamePilot's own: the fork's
   run_trainer_battle_press_A fights whichever battle shows. *)
let wild_menu () =
  Option.fold ~none:false ~some:Sv_readers.Wild_ball_button.shown
    (Battle_press.read_frame ())

let watch_for_wild ~wild (steps : unit Pokemon_battle.Battle.game_steps) =
  let next_event ~timeout_ms =
    let event = steps.next_event ~timeout_ms in
    if event = Pokemon_battle.Battle.Action_menu && wild_menu () then
      wild := true;
    event
  in
  { steps with next_event }

let wild_failure =
  Error
    "SV trainer battle: the battle fought was a wild one (its ball button \
     showed at the action menu), not the trainer's (a walk before it may have \
     taken the wild battle's opening for the trainer's talk)."

(* The battle's result, a wild one's a failure once it is over. *)
let fight ~log ~wild steps script =
  let result = finish ~log (SB.run ~log steps script) in
  if !wild && Result.is_ok result then wild_failure else result

let wild_probes ~picture = function
  | Some template -> Sv_readers.Wild_ball_button.probes ~picture ~template
  | None -> []

(* The Bag's probes only with a heal rule, HP and badge probes only for the
   rules that read them: a battle without a heal rule subscribes what it did
   before, so its replays hold. *)
let probes ~heal ~confirm_intro ~end_on_dialog ~double ~picture =
  let with_hp = Heal_policy.Heal_tally.reads_hp heal in
  Battle_steps.probes ~with_hp ~confirm_intro ~end_on_dialog ~double ~picture ()
  @ (if heal = [] then [] else Sv_readers.Battle_bag.probes ~picture)
  @ (if Heal_policy.Heal_tally.reads_status heal then
       Sv_readers.Battle_status.probes ~picture
     else [])
  @
  if Heal_policy.Heal_tally.reads_hp_fraction heal then
    Sv_readers.Battle_hp.bar_probes ~picture
  else []

(* Heals by [heal]'s rules ({!Heal_policy.Heal_tally}), a double's partner by
   [partner_heal]'s ({!Partner_heal}); confirms an intro line only while no
   battle screen shows ({!Battle_intro}); [end_on_dialog] ends at the talk after
   the battle, where no overworld follows (the fork's STOP_DIALOG: Levincia's
   Hide-and-Seek hides the minimap); tries [moves] in order, the next once the
   game refuses one; [wild_template] fails a wild battle ({!watch_for_wild}). *)
let run ?(heal = []) ?(partner_heal = []) ?bag_icons ?(terastallize = false)
    ?(confirm_intro = false) ?(end_on_dialog = false)
    ?(event_timeout_ms = default_event_timeout_ms) ?(double = false)
    ?(moves = Sv_rules.Action.default_move_slots) ?partner_moves ?wild_template
    ~picture ~log () =
  let script =
    script_for ~heal:(heal @ partner_heal) ~event_timeout_ms ~moves
  in
  let wild = ref false in
  let turn = Double_turn.create () in
  let steps () =
    let battle =
      Battle_steps.make ~terastallize ~confirm_intro ~end_on_dialog ~double
        ~turn ~picture ~log ()
    in
    let battle =
      match partner_moves with
      | Some partner_moves when double ->
          Partner_moves.wrap ~turn ~partner_moves ~moves battle
      | Some _ | None -> battle
    in
    with_heal_rules ~log ~heal ~double ~turn
      ~use_kind:(use_kind ~check_target:false ~log ~picture ~bag_icons)
      battle
    |> Partner_heal.wrap ~log ~turn
         ~rules:(if double then partner_heal else [])
         ~use_kind:(use_kind ~check_target:true ~log ~picture ~bag_icons)
    |> watch_for_wild ~wild
  in
  Effects.with_probes
    (probes ~heal ~confirm_intro ~end_on_dialog ~double ~picture
    @ wild_probes ~picture wild_template
    @ if double && partner_heal <> [] then Partner_heal.probes ~picture else []
    )
    (fun () -> fight ~log ~wild (steps ()) script)
