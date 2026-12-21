module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input
open Walk_and_talk_steps

let blind steps moves =
  (match List.filter_map (Input.stick_move_press ~release_ms:0) moves with
  | [] -> ()
  | presses -> steps.submit presses);
  Ok ()

(* A leg that meets no dialog: one that cuts it is a fall's warp back (or a
   talk the plan does not know), so the leg fails instead of counting as done. *)
let unexpected_dialog failed =
  failed "unexpected_dialog"
    "a dialog cut the timed sticks: a fall's warp back, or a talk the plan \
     does not expect."

let no_talk ~failed check () =
  match check () with
  | Ok Map_walk.Talk_started -> Error (unexpected_dialog failed)
  | r -> r

let gap steps ~name ~by ~until ~wild ~lanes ~no_dialog ?follow ?keyframe
    ?corridor ?stalled () =
  let s : Dodge_sticks.game_steps =
    dodge_sticks_steps steps ?follow ?keyframe ?corridor ?stalled ~ground:lanes
      ~name ~by ~until ~wild ()
  in
  if no_dialog then
    { s with check_interrupt = no_talk ~failed:s.failed s.check_interrupt }
  else s

let timed steps ~name ~by ~until ~wild ~no_dialog =
  let s : Timed_sticks.game_steps =
    timed_sticks_steps steps ~name ~by ~until ~wild
  in
  if no_dialog then
    { s with check_interrupt = no_talk ~failed:s.failed s.check_interrupt }
  else s

let play steps ~name ~by ~until ~wild ~dodge_pokemon ?(lanes = false)
    ?(rim = 0.) ?(no_dialog = false) ?follow ?arrive_x_px ?keyframe ?steer
    ?corridor moves =
  match (wild : Walk.wild) with
  | Fight None -> blind steps moves
  | Flee_and_go
    when dodge_pokemon || lanes || Option.is_some follow
         || Option.is_some keyframe || Option.is_some steer
         || Option.is_some corridor ->
      let probe = Sv_rules.Keyframe_steer.probe_gate keyframe steer in
      let stalled = ref None in
      let s =
        gap steps ~name ~by ~until ~wild ~lanes ~no_dialog ?follow
          ?keyframe:probe ?corridor ~stalled ()
      in
      let r =
        Dodge_sticks.play s ~gap:dodge_pokemon ~lanes ~rim ?follow ?arrive_x_px
          ?keyframe ?steer moves
      in
      (match !stalled with
      | Some ms ->
          Error
            (s.failed "leg_stalled"
               (Printf.sprintf
                  "visual ground flow stalled for %d ms during the corridor \
                   walk."
                  ms))
      | None -> r)
  | Flee_and_go ->
      Timed_sticks.play (timed steps ~name ~by ~until ~wild ~no_dialog) moves
  | Fight (Some _) | Flee | Abort ->
      Timed_sticks.play (timed_sticks_steps steps ~name ~by ~until ~wild) moves
