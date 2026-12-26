module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input
open Walk_and_talk_steps

let blind steps moves =
  match Input.stick_move_presses ~release_ms:0 moves with
  | Error why -> Error (Engine_run.Failure.cause "stick_refused" why)
  | Ok [] -> Ok ()
  | Ok presses -> Ok (steps.submit presses)

let battle_at at_ms = Dodge_sticks.Battle { at_ms; heading_deg = None }

(* The battle menu or a dialog stops the race, cut at the first frame off the
   overworld before it; so does [turn], asked on overworld frames alone. *)
let race_dodge steps cs ~started ~turn ~keep:_ : Dodge_sticks.stop option =
  let gone_at = ref None and stopped = ref None in
  let stop ({ screen; t_ms; battle_slot } : raced_frame) seen =
    let first_gone = Option.value ~default:t_ms !gone_at in
    if Option.is_some battle_slot || screen.dialog <> No_dialog then
      stopped := Some (battle_at first_gone)
    else if not screen.overworld then gone_at := Some first_gone
    else (
      gone_at := None;
      if turn ~t_ms seen then stopped := Some (Dodge_sticks.Turn t_ms));
    Option.is_some !stopped
  in
  let (_ : bool) = steps.race_dodging cs ~started ~stop in
  !stopped

(* The two re-aims are for a followed landmark and for waypoint key frames; a
   walk that only dodges has neither, so nothing calls them. *)
let dodge_steps steps ~no_dialog (s : Timed_sticks.game_steps) :
    Dodge_sticks.game_steps =
  {
    race = race_dodge steps;
    check_interrupt =
      (if no_dialog then Timed_sticks.no_talk ~failed:s.failed s.check_interrupt
       else s.check_interrupt);
    reaim_after_flee = (fun _ -> Ok ());
    reaim_keyframe = (fun _ ~turned:_ ~at_ms:_ -> Ok ());
    now = s.now;
    failed = s.failed;
    log = s.log;
  }

let play steps ~name ~by ~until ~wild ~no_dialog ~dodge_pokemon moves =
  let timed () = timed_sticks_steps steps ~name ~by ~until ~wild in
  match (wild : Walk.wild) with
  | Fight None -> blind steps moves
  | Flee_and_go when dodge_pokemon ->
      Dodge_sticks.play (dodge_steps steps ~no_dialog (timed ())) moves
  | Fight (Some _) | Flee | Flee_and_go | Abort ->
      Timed_sticks.play ~no_dialog (timed ()) moves
