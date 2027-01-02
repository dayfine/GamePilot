(* A source of a walk's way that answers by the event alone, and corrects the
   estimate by it. *)
let rec source ?(ground = []) ?(beside = Sv_rules.Route_legs.nothing_beside)
    ?course ?(downhill = false) ?(corrects = fun _ estimate -> estimate) ~camera
    answer : Sv_dodging.Way_source.t =
  {
    probes = [];
    on =
      (fun estimate event ->
        let next =
          source ~ground ~beside ?course ~downhill ~corrects ~camera answer
        in
        { answer = answer event; estimate = corrects event estimate; next });
    course = (fun _ ~t_ms:_ -> course);
    on_level_ground = (fun _ ~t_ms:_ -> false);
    downhill;
    beside;
    ground;
    companions = false;
    camera;
  }

(* A source's camera that wishes this, by the estimate and the times it is told:
   until it is something else than [As_it_is], and from then on nothing. *)
let wishes_once wish_at : Sv_dodging.Way_source.camera =
  let left_alone = Sv_dodging.Way_source.camera_left_alone in
  let rec asked () =
    let wish estimate ~on_level_ground:_ ~downhill:_ ~t_ms ~start_ms =
      match wish_at estimate ~t_ms ~start_ms with
      | Sv_ways.Path_sticks.As_it_is -> (Sv_ways.Path_sticks.As_it_is, asked ())
      | Tilt _ as wish -> (wish, left_alone)
    in
    { left_alone with wish; on = (fun _ -> asked ()) }
  in
  asked ()
