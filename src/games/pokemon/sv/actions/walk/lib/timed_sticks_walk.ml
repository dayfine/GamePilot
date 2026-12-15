module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input
open Walk_and_talk_steps

let blind steps moves =
  (match List.filter_map (Input.stick_move_press ~release_ms:0) moves with
  | [] -> ()
  | presses -> steps.submit presses);
  Ok ()

let play steps ~name ~by ~until ~wild ~wide_berth ?(lanes = false) ?(rim = 0.)
    ?follow moves =
  match (wild : Walk.wild) with
  | Fight None -> blind steps moves
  | Flee_and_go when wide_berth || lanes || Option.is_some follow ->
      Berth_sticks.play
        (berth_sticks_steps steps ?follow ~ground:lanes ~name ~by ~until ~wild
           ())
        ~berth:wide_berth ~lanes ~rim ?follow moves
  | Fight (Some _) | Flee | Flee_and_go | Abort ->
      Timed_sticks.play (timed_sticks_steps steps ~name ~by ~until ~wild) moves
