module BS = Pokemon_battle.Battle_script
module SB = Pokemon_battle.Scripted_battle

let default_max_menus = 60
let default_event_timeout_ms = 240_000
let default_send_ins = List.init 5 (fun i -> { BS.slot = i + 1; then_ = None })

let make_script ?heal ~moves () : unit BS.t =
  BS.make ~send_ins:default_send_ins ?heal
    ~level_up:Battle_level_up_steps.policy ~max_menus:default_max_menus
    ~event_timeout_ms:default_event_timeout_ms
    (Attack { slots = moves; target = Default; backups = [] })

let script ~moves = make_script ~moves ()

let script_for ~heal_max_uses ~moves =
  if heal_max_uses > 0 then
    let heal : unit BS.heal =
      {
        item = { Pokemon_battle.Battle.pocket = (); row = 0; on_slot = Some 0 };
        max_uses = heal_max_uses;
      }
    in
    make_script ~heal ~moves ()
  else script ~moves

let finish ~log = function
  | SB.Over summary ->
      log ("SV trainer battle: " ^ SB.describe (SB.Over summary));
      Ok ()
  | SB.Failed { why; summary } ->
      Error
        (Printf.sprintf "SV trainer battle: %s"
           (SB.describe (SB.Failed { why; summary })))

(* A wild battle the event met instead of the trainer's (05.20 testing-15: a
   walk took a wild Glimmet's opening for the grunt's talk, and this event
   beat the Glimmet and passed): its ball button at an action menu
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

let wild_probes ~picture = function
  | Some template -> Sv_readers.Wild_ball_button.probes ~picture ~template
  | None -> []

(* Heals reactively from Medicine row 0 when [heal_max_uses] > 0; confirms an
   intro line only while no battle screen shows ({!Battle_intro}); with
   [end_on_dialog] ends at the talk after the battle, as the fork's
   [BattleStopCondition::STOP_DIALOG], where no overworld follows (Levincia's
   Hide-and-Seek hides the minimap); tries [moves] in order, the next once the
   game refuses one; with [wild_template] fails a wild battle
   ({!watch_for_wild}). *)
let run ?(heal_max_uses = 0) ?(terastallize = false) ?(confirm_intro = false)
    ?(end_on_dialog = false) ?(double = false)
    ?(moves = Sv_rules.Action.default_move_slots) ?wild_template ~picture ~log
    () =
  let with_hp = heal_max_uses > 0 in
  let script = script_for ~heal_max_uses ~moves in
  let wild = ref false in
  Effects.with_probes
    (Battle_steps.probes ~with_hp ~confirm_intro ~end_on_dialog ~double ~picture
       ()
    @ wild_probes ~picture wild_template)
    (fun () ->
      let steps =
        Battle_steps.make ~terastallize ~confirm_intro ~end_on_dialog ~double
          ~picture ~log ()
      in
      let result =
        finish ~log (SB.run ~log (watch_for_wild ~wild steps) script)
      in
      if !wild && Result.is_ok result then wild_failure else result)
