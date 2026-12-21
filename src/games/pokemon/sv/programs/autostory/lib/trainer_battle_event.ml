(* A heal rule of an item kind finds its item by the Bag's icons, read from
   the repo when the battle starts. *)
let bag_icons heal =
  let by_kind (r : Heal_policy.Heal_rule.t) =
    match r.item with Kind _ -> true | Row _ -> false
  in
  if not (List.exists by_kind heal) then Ok None
  else
    Result.bind
      (Repo_io.Repo_files.read_json Sv_readers.Battle_bag_icons.asset)
      Sv_readers.Battle_bag_icons.of_json
    |> Result.map Option.some

let ms_per_s = 1_000

let fight_trainer ~(backend : Wire.backend) ~log ~heal ~terastallize
    ~terastallize_every_turn ~confirm_intro ~end_on_dialog ~event_timeout_s
    ~double ~moves ~partner_moves ~wild_template ~partner_heal bag_icons =
  Sv_actions.Trainer_battle.run ~heal ~partner_heal ?bag_icons ~terastallize
    ~terastallize_every_turn ~confirm_intro ~end_on_dialog
    ~event_timeout_ms:(event_timeout_s * ms_per_s)
    ~double ~moves ?partner_moves ~wild_template ~picture:backend.viewport ~log
    ()

(* The wild ball button's template is read from the repo when the battle
   starts. *)
let run ~(backend : Wire.backend) ~log ~heal ~partner_heal ~terastallize
    ~terastallize_every_turn ~confirm_intro ~end_on_dialog ~event_timeout_s
    ~double ~moves ~partner_moves =
  match Repo_io.Repo_files.read_bytes Sv_readers.Wild_ball_button.template with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "trainer_battle" e)
  | Ok png ->
      let wild_template = Effects.upload_template png in
      let fight =
        fight_trainer ~backend ~log ~heal ~terastallize ~terastallize_every_turn
          ~confirm_intro ~end_on_dialog ~event_timeout_s ~double ~moves
          ~partner_moves ~wild_template ~partner_heal
      in
      Result.bind (bag_icons (heal @ partner_heal)) fight
      |> Result.map_error
           (Engine_run.Failure.cause ~repeats:false "trainer_battle")
