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

(* Heals reactively from Medicine row 0 when [heal_max_uses] > 0; confirms an
   intro line only while no battle screen shows ({!Battle_intro}); with
   [end_on_dialog] ends at the talk after the battle, as the fork's
   [BattleStopCondition::STOP_DIALOG], where no overworld follows (Levincia's
   Hide-and-Seek hides the minimap); tries [moves] in order, the next once the
   game refuses one. *)
let run ?(heal_max_uses = 0) ?(terastallize = false) ?(confirm_intro = false)
    ?(end_on_dialog = false) ?(double = false)
    ?(moves = Sv_rules.Action.default_move_slots) ~picture ~log () =
  let with_hp = heal_max_uses > 0 in
  let script = script_for ~heal_max_uses ~moves in
  Effects.with_probes
    (Battle_steps.probes ~with_hp ~confirm_intro ~end_on_dialog ~double ~picture
       ()) (fun () ->
      let steps =
        Battle_steps.make ~terastallize ~confirm_intro ~end_on_dialog ~double
          ~picture ~log ()
      in
      finish ~log (SB.run ~log steps script))
