(* By default a wild miss is caught Spore first, so the hook neither shrugs off balls nor
   catches Effect Spore's poison (testing-3: an awake one broke 5 balls). The
   Spore user never heals (floor 0): the bag's first item is no potion, and a
   heal ended the catch (testing-4). A foe with catch rate under 50 (Gyarados,
   Onix, 45) is left uncaught: asleep at full HP a Gyarados broke 6 balls
   (testing-4). The fork catches every miss (PokemonFRLG_WildRng.cpp); 50, not
   #511's 100, so Fearow and Persian (90) and Marowak (75), asleep in Ultra
   Balls, still give their samples. *)
let spore = "spore"
let spore_move_slot = 1
let max_balls = 10
let min_catch_rate = 50

type opening = Spore_first | Balls_only

let arg = "calibration_catch"
let ( let* ) = Result.bind

(* A field of the wrong type counts as not given: its own reader reports it. *)
let given read = Option.join (Result.to_option read)

let catch_mode ~options args =
  match Run_options.find options "catch_mode" with
  | Some _ as chosen -> chosen
  | None -> given (Json_field.string_opt ~where:"" "catch_mode" args)

let names_another_move args =
  match Json_field.find "status_move" args with
  | Some (`Int slot) -> slot <> spore_move_slot
  | Some _ | None -> false

(* The catch mode that would use the lead's move 1 on the shiny itself. *)
let attacks_the_shiny ~options args =
  match catch_mode ~options args with
  | Some "spore_ball" as mode -> mode
  | Some ("phase1" | "phase2") as mode when not (names_another_move args) ->
      mode
  | Some _ | None -> None

let is_on ~default name args =
  Result.value ~default (Json_field.bool_or ~where:"" ~default name args)

(* Why no miss of the plan would be caught this way. *)
let unused args =
  let on_mgba =
    given (Json_field.string_opt ~where:"" "frame_model" args) = Some "mgba"
  in
  if Wild_encounter_method.hunt_kind args = Safari then
    Some "the Safari Zone's catch has its own turns"
  else if not (is_on ~default:(not on_mgba) "visual_shiny_check" args) then
    Some "no miss is caught without visual_shiny_check"
  else if on_mgba && not (is_on ~default:false "keep_plain" args) then
    Some "no miss is caught on mGBA without keep_plain"
  else None

let balls_only ~options ~where args =
  match (attacks_the_shiny ~options args, unused args) with
  | Some mode, _ ->
      Json_field.error
        "%s%s throw_only is for a lead without Spore, but catch_mode %s uses \
         its move 1 on the shiny: use catch_mode throw_only"
        where arg mode
  | None, Some reason ->
      Json_field.error "%s%s throw_only does nothing here: %s" where arg reason
  | None, None -> Ok Balls_only

let decode ~options ~where args =
  let* given = Json_field.string_opt ~where arg args in
  match given with
  | None | Some "spore" -> Ok Spore_first
  | Some "throw_only" -> balls_only ~options ~where args
  | Some other ->
      Json_field.error "%s%s is %s, not spore or throw_only" where arg other

let hard_to_catch species =
  match Catch_ball_budget.catch_rate species with
  | Some rate -> rate < min_catch_rate
  | None -> false

let spore_policy ~ball =
  let p = Catch_policies.spore_ball_policy ~ball_name:ball ~max_balls () in
  let never_heal (r : Pokemon_catch.Catch_state.role_config) =
    { r with hp_floor = 0.0 }
  in
  { p with status_setter = Option.map never_heal p.status_setter }

let balls_only_policy ~ball =
  let p = Catch_policies.spore_ball_policy ~ball_name:ball ~max_balls () in
  { p with status_setter = None; reapply_status = false }

let policy ?(opening = Spore_first) ~log ~ball ~species () =
  match species () with
  | Some s when hard_to_catch s ->
      log
        (Printf.sprintf "Wild RNG: a %s (catch rate under %d) is not caught." s
           min_catch_rate);
      None
  | Some _ | None -> (
      match opening with
      | Spore_first -> Some (spore_policy ~ball)
      | Balls_only -> Some (balls_only_policy ~ball))
