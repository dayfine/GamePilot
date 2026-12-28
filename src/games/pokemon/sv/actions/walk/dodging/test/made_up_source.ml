(* A source of a walk's way that answers by the event alone. *)
let rec source ?(ground = []) ~camera answer : Sv_dodging.Way_source.t =
  {
    probes = [];
    on =
      (fun estimate event ->
        let next = source ~ground ~camera answer in
        { answer = answer event; estimate; next });
    course = (fun _ ~t_ms:_ -> None);
    on_level_ground = (fun _ ~t_ms:_ -> false);
    ground;
    camera;
  }

(* A source's camera that wishes this, by the times it is told, and from then on
   nothing. *)
let wishes_once wish_at : Sv_dodging.Way_source.camera =
  let left_alone = Sv_dodging.Way_source.camera_left_alone in
  let wish _ ~on_level_ground:_ ~t_ms ~start_ms =
    (wish_at ~t_ms ~start_ms, left_alone)
  in
  { left_alone with wish; on = (fun _ -> { left_alone with wish }) }
