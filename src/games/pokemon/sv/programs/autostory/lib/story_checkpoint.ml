module Walk_and_talk = Sv_walk.Walk_and_talk
module Live_walk_and_talk = Sv_walk.Live_walk_and_talk
module Overworld_menu = Sv_walk.Overworld_menu
module Star_barrage = Sv_actions.Star_barrage
module Travel_change = Sv_walk.Travel_change

let unsupported what =
  Error (Engine_run.Failure.cause ~repeats:true "unsupported" what)

let new_game_action ~options ~new_game _event args =
  match New_game_event.choices ~options args with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" e)
  | Ok choices -> new_game choices

let ignoring_args play _event _args = play ()

let is_walk_or_talk (event : Sv_engine.Plan.event) =
  match event.kind with
  | Game
      ( Walk _ | Press_button _ | Mash_button _ | Mash_until_overworld _
      | Open_menu | Ensure_overworld | Dismount | Trainer_battle _
      | Titan_battle _ | Olive_roll | Star_barrage _ | Fly _
      | Fly_to_overlapping_flypoint | Remember_moves _ | Lead_with _
      | Party_check _ | Mash_until_white_triangle _ | Mash_until_prompt _
      | Mart _ ) ->
      true
  | Talk -> true
  | Save | Answer _ | Scene | Named_action _ | Game Opening_movie -> false

let walks_and_talks (checkpoint : Sv_engine.Plan.checkpoint) =
  List.exists is_walk_or_talk checkpoint.events

(* The id of the checkpoint's last walk, which ends on foot. *)
let last_walk (checkpoint : Sv_engine.Plan.checkpoint) =
  List.fold_left
    (fun last (event : Sv_engine.Plan.event) ->
      match event.kind with Game (Walk _) -> Some event.id | _ -> last)
    None checkpoint.events

(* A walk from how the player travels now ([travel], on foot at the
   checkpoint's start), which then holds how it ends. The last walk ends on
   foot, so no checkpoint saves while mounted. *)
let tracked_walk ~walk_and_talk ~travel ~last ~name walk =
  let ends_on_foot = last = Some name in
  let play steps =
    Walk_and_talk.walk steps ~name ~from:!travel ~ends_on_foot walk
  in
  let set after = travel := after in
  walk_and_talk (fun steps -> Result.map set (play steps))

(* A fly lands on foot: the main menu's ride row reads dark right after one
   (Sv_readers.Ride_indicator). *)
let tracked_fly ~(backend : Wire.backend) ~walk_and_talk ~travel ~name fly =
  let fly () =
    walk_and_talk (fun steps -> fly (Walk_and_talk.menu_steps steps ~name))
  in
  (* The region's and the place menu's probes only while flying: the walks'
     recorded wire logs hold none. *)
  let probes =
    Sv_readers.Map_region.probes ~picture:backend.viewport
    @ Sv_readers.Map_place_menu.probes ~picture:backend.viewport
  in
  let result = Effects.with_probes probes fly in
  if Result.is_ok result then travel := Travel_change.Known On_foot;
  result

let titan_battle ~(backend : Wire.backend) ~log ~phases ~ends ~double_phases
    ~moves =
  let steps =
    Sv_actions.Titan_battle.live_game_steps ~moves ~picture:backend.viewport
      ~log
  in
  Result.map_error
    (Engine_run.Failure.cause ~repeats:false "titan_battle")
    (Sv_actions.Titan_battle.run ~double_phases steps ~phases ~ends)

let remember_moves ~(backend : Wire.backend) ~log ~member ~moves =
  let module RM = Sv_actions.Remember_moves in
  Result.map_error
    (Engine_run.Failure.cause ~repeats:false "remember_moves")
    (Effects.with_probes (RM.probes ~picture:backend.viewport) (fun () ->
         RM.run (RM.live_game_steps ~log) ~member ~moves))

(* An event that reads the party's summary pages: [lead_with], [party_check]. *)
let party_event name probes play ~(backend : Wire.backend) =
  Result.map_error
    (Engine_run.Failure.cause ~repeats:false name)
    (Effects.with_probes (probes ~picture:backend.viewport) play)

(* The triangle's template is read from the repo when the event runs, as
   Live_map_tutorial reads its own. *)
let mash_until_white_triangle ~(backend : Wire.backend) ~button ~limit_ms =
  match Repo_io.Repo_files.read_bytes Sv_readers.White_triangle.template with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "white_triangle" e)
  | Ok template_png ->
      Sv_actions.Mash_until_white_triangle.run ~picture:backend.viewport
        ~template_png
        ~button:(Sv_actions.Story_input.plan_button button)
        ~limit_ms

(* The barrage reads the minimap from the overworld's ball. *)
let barrage_steps (steps : Walk_and_talk.game_steps) ~name =
  Star_barrage.story_game_steps ~submit:steps.submit
    ~minimap_shown:(fun () -> (steps.read_screen ()).overworld)
    ~face:(Walk_and_talk.face_heading steps ~name)
    ~log:steps.log

let star_barrage ~name ~steps:script ~lets_go_wait_ms ~end_wait_ms steps =
  Star_barrage.run
    (barrage_steps steps ~name)
    ~steps:script ~lets_go_wait_ms ~end_wait_ms

(* Any event but a walk may end a ride (a battle, a scene, a load): the next
   walk reads the main menu's ride row first. *)
let after_other_event ~travel (event : Sv_engine.Plan.event) =
  match event.kind with
  | Game (Walk _) -> ()
  | _ -> travel := Travel_change.after_other_event !travel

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

let fight_trainer ~(backend : Wire.backend) ~log ~heal ~terastallize
    ~confirm_intro ~end_on_dialog ~double ~moves ~wild_template bag_icons =
  Sv_actions.Trainer_battle.run ~heal ?bag_icons ~terastallize ~confirm_intro
    ~end_on_dialog ~double ~moves ~wild_template ~picture:backend.viewport ~log
    ()

(* The wild ball button's template is read from the repo when the battle
   starts, as the white triangle's is above. *)
let trainer_battle ~(backend : Wire.backend) ~log ~heal ~terastallize
    ~confirm_intro ~end_on_dialog ~double ~moves =
  match Repo_io.Repo_files.read_bytes Sv_readers.Wild_ball_button.template with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "trainer_battle" e)
  | Ok png ->
      let wild_template = Effects.upload_template png in
      Result.bind (bag_icons heal)
        (fight_trainer ~backend ~log ~heal ~terastallize ~confirm_intro
           ~end_on_dialog ~double ~moves ~wild_template)
      |> Result.map_error
           (Engine_run.Failure.cause ~repeats:false "trainer_battle")

let mart ~name ~picture order steps =
  Sv_walk.Mart_purchase.run_in_checkpoint steps ~picture ~name order

(* The game's own actions past walking and talking: battles, the Olive roll,
   Star barrages, flights and move reminders. *)
let run_battle_or_travel ~log ~(backend : Wire.backend) ~walk_and_talk ~travel
    ~name : Sv_rules.Action.t -> _ = function
  | Trainer_battle
      { heal; terastallize; confirm_intro; end_on_dialog; double; moves } ->
      trainer_battle ~backend ~log ~heal ~terastallize ~confirm_intro
        ~end_on_dialog ~double ~moves
  | Titan_battle { phases; ends; double_phases; moves; _ } ->
      titan_battle ~backend ~log ~phases ~ends ~double_phases ~moves
  | Olive_roll ->
      walk_and_talk
        (Live_walk_and_talk.olive_roll ~picture:backend.viewport ~name)
  | Star_barrage { steps; lets_go_wait_ms; end_wait_ms } ->
      walk_and_talk (star_barrage ~name ~steps ~lets_go_wait_ms ~end_wait_ms)
  | Fly { zoom; route; _ } ->
      tracked_fly ~backend ~walk_and_talk ~travel ~name (fun steps ->
          Overworld_menu.fly steps ~zoom ~route)
  | Fly_to_overlapping_flypoint ->
      tracked_fly ~backend ~walk_and_talk ~travel ~name
        Overworld_menu.fly_to_overlapping_flypoint
  | Remember_moves { member; moves } ->
      remember_moves ~backend ~log ~member ~moves
  | Lead_with { moves } ->
      party_event "lead_with" Sv_actions.Party_lead.probes ~backend (fun () ->
          Sv_actions.Party_lead.(run (live_game_steps ~log) ~moves))
  | Party_check { slots } ->
      party_event "party_check" Sv_actions.Party_check.probes ~backend
        (fun () -> Sv_actions.Party_check.(run (live_game_steps ~log) ~slots))
  | Mash_until_white_triangle { button; limit_ms } ->
      mash_until_white_triangle ~backend ~button ~limit_ms
  | Mart order -> walk_and_talk (mart ~name ~picture:backend.viewport order)
  | Opening_movie | Walk _ | Press_button _ | Mash_button _
  | Mash_until_overworld _ | Mash_until_prompt _ | Open_menu | Ensure_overworld
  | Dismount ->
      Error
        (Engine_run.Failure.cause ~repeats:false "dispatch"
           "a walk or talk action reached the battle and travel dispatch")

let prompt_steps (steps : Walk_and_talk.game_steps) ~name :
    Sv_walk.Mash_until_prompt.game_steps =
  let module Input = Sv_actions.Story_input in
  {
    read_dialog = (fun () -> (steps.read_screen ()).dialog);
    press_a = (fun () -> Input.press steps.submit Wire.A);
    wait = Input.wait steps.submit;
    now = steps.now;
    failed =
      (fun kind message ->
        Engine_run.Failure.cause kind ("SV " ^ name ^ ": " ^ message));
  }

let mash_until_prompt ~name ~settle_ms ~limit_ms steps =
  Result.map
    (fun () ->
      steps.Walk_and_talk.log ("SV " ^ name ^ ": a choice prompt shows."))
    (Sv_walk.Mash_until_prompt.run (prompt_steps steps ~name) ~settle_ms
       ~limit_ms)

(* Off the ride; on foot after. *)
let dismount ~walk_and_talk ~travel ~name =
  let result = walk_and_talk (Walk_and_talk.dismount ~name) in
  if Result.is_ok result then travel := Travel_change.Known On_foot;
  result

(* The game's own actions; a {!Walk_and_talk} step's lines start with the
   event's id. *)
let run_own ~log ~(backend : Wire.backend) ~l_stick_png ~walk_and_talk ~travel
    ~last (event : Sv_engine.Plan.event) : Sv_rules.Action.t -> _ =
  let name = event.id in
  after_other_event ~travel event;
  function
  | Opening_movie ->
      Result.map_error
        (Engine_run.Failure.cause ~repeats:true "opening_movie")
        (Opening_movie.run ~backend ~l_stick_png)
  | Walk walk -> tracked_walk ~walk_and_talk ~travel ~last ~name walk
  | Press_button { button; count; wait_ms } ->
      walk_and_talk (Walk_and_talk.press_button ~button ~count ~wait_ms)
  | Mash_button { button; duration_ms; wait_ms } ->
      walk_and_talk (Walk_and_talk.mash_button ~button ~duration_ms ~wait_ms)
  | Mash_until_overworld { button; b_after_a; stop_on_overworld } ->
      walk_and_talk
        (Walk_and_talk.mash_until_overworld ~name ~button ~b_after_a
           ~stop_on_overworld)
  | Mash_until_prompt { settle_ms; limit_ms } ->
      walk_and_talk (mash_until_prompt ~name ~settle_ms ~limit_ms)
  | Open_menu -> walk_and_talk (Walk_and_talk.open_menu ~name)
  | Ensure_overworld -> walk_and_talk (Walk_and_talk.ensure_overworld ~name)
  | Dismount -> dismount ~walk_and_talk ~travel ~name
  | other ->
      run_battle_or_travel ~log ~backend ~walk_and_talk ~travel ~name other

let run_builtin ~save ~walk_and_talk ~travel (event : Sv_engine.Plan.event) =
  after_other_event ~travel event;
  match event.kind with
  | Save -> save ()
  | Talk -> walk_and_talk (Walk_and_talk.talk ~name:event.id)
  | Answer _ | Scene | Named_action _ | Game _ -> unsupported event.id

let game_actions ~options ~new_game ~change_settings ~map_tutorial ~pick_starter
    ~rescue_legendary =
  [
    ("new_game", new_game_action ~options ~new_game);
    ("change_settings", ignoring_args change_settings);
    ("map_tutorial", ignoring_args map_tutorial);
    ("pick_starter", ignoring_args pick_starter);
    ("rescue_legendary", ignoring_args rescue_legendary);
  ]

(* The end save, which the fork does not make (its next checkpoint saves
   first): an end the run reached is kept even when the game is closed before
   the next checkpoint. None after the new game, which ends in the opening
   movie, before the game can save. *)
let end_save ~log ~save (checkpoint : Sv_engine.Plan.checkpoint) () =
  if New_game_event.starts_from_home checkpoint then (
    log "[Run] the new game ends in the opening movie: nothing to save yet";
    Ok ())
  else save ()

let run ?on_event ?save_end ~log ~backend ~l_stick_png ~options ~new_game
    ~change_settings ~map_tutorial ~pick_starter
    ?(rescue_legendary = fun () -> unsupported "rescue_legendary")
    ~walk_and_talk ~save checkpoint =
  let travel = ref (Travel_change.Known On_foot) in
  let last = last_walk checkpoint in
  let game : Sv_engine.Game.t =
    {
      run_own = run_own ~log ~backend ~l_stick_png ~walk_and_talk ~travel ~last;
      log;
      run_builtin = run_builtin ~save ~walk_and_talk ~travel;
      game_actions =
        game_actions ~options ~new_game ~change_settings ~map_tutorial
          ~pick_starter ~rescue_legendary;
      flag_holds = (fun _ -> false);
      position = (fun () -> None);
      pose_matches = None;
      move_to_start = None;
      between_rounds = (fun () -> unsupported "repeat");
      save = end_save ~log ~save checkpoint;
      reload = (fun () -> unsupported "no reload of the save yet");
    }
  in
  Sv_engine.Runner.run ?on_event ?save_end game checkpoint
