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
