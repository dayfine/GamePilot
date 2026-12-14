let ( let* ) = Result.bind

(* L: the camera swings behind the player, who faces the way the glide flew,
   so the landing shows what lies ahead. *)
let recenter steps =
  Sv_walk.Camera_turn.recenter
    (Sv_walk.Walk_and_talk_steps.turn_steps steps ~name:"glide");
  Ok ()

let run ~walk ~walk_and_talk ~name (g : Sv_rules.Glide.t) =
  let camera = ref g.face_deg in
  let read steps =
    Sv_walk.Walk_and_talk.camera_heading steps ~name ~fallback_deg:g.face_deg
    |> Result.map (fun h -> camera := h)
  in
  let* () = walk Sv_rules.Glide.mount in
  let* () = walk_and_talk read in
  let* () = walk (Sv_rules.Glide.fly ~camera_deg:!camera g) in
  walk_and_talk recenter
