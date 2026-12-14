let ( let* ) = Result.bind

let run ~walk ~walk_and_talk ~name (g : Sv_rules.Glide.t) =
  let camera = ref g.face_deg in
  let read steps =
    Sv_walk.Walk_and_talk.camera_heading steps ~name ~fallback_deg:g.face_deg
    |> Result.map (fun h -> camera := h)
  in
  let* () = walk Sv_rules.Glide.mount in
  let* () = walk_and_talk read in
  walk (Sv_rules.Glide.fly ~camera_deg:!camera g)
