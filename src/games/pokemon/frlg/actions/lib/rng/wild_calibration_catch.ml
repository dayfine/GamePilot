(* A wild miss is caught Spore first, so the hook neither shrugs off balls nor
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

let opening_of_args ~where args =
  let ( let* ) = Result.bind in
  let* given = Json_field.string_opt ~where arg args in
  match given with
  | None | Some "spore" -> Ok Spore_first
  | Some "throw_only" -> Ok Balls_only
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
