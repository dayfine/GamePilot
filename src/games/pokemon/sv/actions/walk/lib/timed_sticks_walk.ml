module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input
module Estimate = Sv_place.Walk_estimate
open Walk_and_talk_steps

let blind steps moves =
  match Input.stick_move_presses ~release_ms:0 moves with
  | Error why -> Error (Engine_run.Failure.cause "stick_refused" why)
  | Ok [] -> Ok ()
  | Ok presses -> Ok (steps.submit presses)

(* A dialog shown for less is a wrong reading: stopping for it would let the
   stick go. *)
let dialog_ms = 300.

(* Off the overworld only a person's grey box is one: a wild battle's opening
   fades to black, which reads as the teal box printing. *)
let dialog_up (s : screen) = s.dialog <> No_dialog && (s.overworld || s.grey_box)

(* Area Zero's separation dialog ("You hurried back to the others...") is a
   finished teal box with its white advance arrow on a pure-black screen; a
   fade-to-black has no white arrow and a story talk has a grey box or the
   overworld. *)
let least_black_overhead = 0.95

let fell_dialog (s : screen) (m : Effects.measurements) =
  (not s.overworld) && (not s.grey_box) && s.dialog = Finished
  && Option.fold ~none:false
       ~some:(fun dark -> dark >= least_black_overhead)
       (Sv_readers.Floor_underfoot.dark_overhead m)

let held_for since_ref ~t_ms active =
  let since = Option.value ~default:t_ms !since_ref in
  since_ref := if active then Some since else None;
  active && t_ms -. since >= dialog_ms

let stop_reason ~dialog_at ~fell_at ~first_gone
    ({ screen; measured; battle_slot } : raced_frame) =
  let t_ms = measured.t_ms in
  let dialog = dialog_up screen in
  let fell = fell_dialog screen measured in
  if held_for fell_at ~t_ms fell then `Stop Sv_dodging.Dodge_sticks.Fell
  else if Option.is_some battle_slot || held_for dialog_at ~t_ms dialog then
    `Stop (Sv_dodging.Dodge_sticks.Battle first_gone)
  else if dialog || fell || not screen.overworld then `Off
  else `Overworld

(* The battle menu or a dialog that stays stops the race, cut at the first frame
   off the overworld before it; so does [turn], asked on overworld frames alone.
   [heading] keeps the camera's, for a battle that turns it. *)
let race_dodge steps ~heading ~estimate ~probes cs ~course ~downhill ~started
    ~turn ~keep : Sv_dodging.Dodge_sticks.stop option =
  let gone_at = ref None
  and dialog_at = ref None
  and fell_at = ref None
  and stopped = ref None in
  let stop ({ screen; measured; _ } as frame : raced_frame) seen =
    let t_ms = measured.t_ms in
    let first_gone = Option.value ~default:t_ms !gone_at in
    (match stop_reason ~dialog_at ~fell_at ~first_gone frame with
    | `Stop reason -> stopped := Some reason
    | `Off -> gone_at := Some first_gone
    | `Overworld ->
        gone_at := None;
        Option.iter
          (fun n -> heading := Some (Camera_turn.heading_of_north_angle n))
          screen.north;
        if turn measured seen then
          stopped := Some (Sv_dodging.Dodge_sticks.Turn t_ms));
    Option.is_some !stopped
  in
  let on_a_turn keep () =
    match !stopped with
    | Some (Sv_dodging.Dodge_sticks.Turn _) -> keep ()
    | Some (Battle _ | Fell) | None -> false
  in
  let keep = Option.map on_a_turn keep in
  let walk : Sv_dodging.Frame_listener.walk = { estimate; course; downhill } in
  let (_ : bool) = steps.race_dodging cs ~walk ~probes ~started ~stop ~keep in
  !stopped

(* After a wild battle the camera is turned back, where the walk's [wild] turns
   it back. *)
let turned_back (s : Timed_sticks.game_steps) heading () =
  Result.bind (s.check_interrupt ())
    (fun (intr : Sv_actions.Walk_interrupt.t) ->
      match intr with
      | Battle_over ->
          Timed_sticks.turn_back s !heading |> Result.map (fun () -> intr)
      | Continue | Talk_started | Battle_started -> Ok intr)

let dodge_steps steps ~no_dialog ~estimate ~probes (s : Timed_sticks.game_steps)
    : Sv_dodging.Dodge_sticks.game_steps =
  let heading = ref None in
  let check_interrupt = turned_back s heading in
  {
    race = race_dodge steps ~heading ~estimate ~probes;
    check_interrupt =
      (if no_dialog then Timed_sticks.no_talk ~failed:s.failed check_interrupt
       else check_interrupt);
    now = s.now;
    failed = s.failed;
    log = s.log;
  }

(* A walk whose sticks are given whole, from the plan. *)
let given_whole (steps : game_steps) =
  Estimate.start steps.delays Sv_motion.Motion.on_foot_by_push
    ~tilt:Estimate.usual_tilt Sv_motion.Walk_pose.origin

(* On foot a walk that would flee a wild battle, or end at one, always dodges the
   Pokémon in view. A ride runs over what it meets, and a walk that fights wants
   its battle. *)
let dodges ~by ~(wild : Walk.wild) =
  match wild with
  | Flee | Flee_and_go | Abort -> not (Walk.mounted by)
  | Fight _ -> false

let dodging ~estimate steps ~name ~by ~until ~wild ~no_dialog moves =
  let timed = timed_sticks_steps steps ~name ~by ~until ~wild in
  Sv_dodging.Dodge_sticks.play ~room:Sv_avoid.Free_way.not_measured ~estimate
    (dodge_steps steps ~no_dialog ~estimate ~probes:[] timed)
    moves

let play steps ~name ~by ~until ~wild ~no_dialog ~dodge_pokemon moves =
  match (wild : Walk.wild) with
  | Fight None -> blind steps moves
  | (Flee | Flee_and_go | Abort) when dodge_pokemon || dodges ~by ~wild ->
      let estimate = ref (given_whole steps) in
      dodging ~estimate steps ~name ~by ~until ~wild ~no_dialog moves
  | Fight (Some _) | Flee | Flee_and_go | Abort ->
      Timed_sticks.play ~no_dialog
        (timed_sticks_steps steps ~name ~by ~until ~wild)
        moves

let scene : Walk.until option -> Sv_dodging.Dodge_sticks.scene = function
  | Some Dialog_if_any -> May_come
  | _ -> Must_come

let asking steps ~name ~until ~wild source ~estimate opening =
  let by = Walk.On_foot in
  let probes = Sv_dodging.Way_source.probes source in
  let timed = timed_sticks_steps steps ~name ~by ~until:None ~wild in
  Sv_dodging.Dodge_sticks.play_asking ~room:Sv_avoid.Free_way.not_measured
    ~estimate ~scene:(scene until)
    (dodge_steps steps ~no_dialog:false ~estimate ~probes timed)
    source opening

let ahead (x, y) ~ms : Walk.stick_move =
  { x; y; right_stick = (0., 0.); hold_ms = ms; jump = false; dash = false }

let push_dodging steps ~name ~by ~until ~wild =
  let push ~stick ~ms =
    let estimate = ref (given_whole steps) in
    dodging ~estimate steps ~name ~by ~until ~wild ~no_dialog:false
      [ ahead stick ~ms ]
  in
  if dodges ~by ~wild then Some push else None
