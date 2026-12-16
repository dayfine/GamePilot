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

let policy ~log ~ball ~species =
  match species () with
  | Some s when hard_to_catch s ->
      log
        (Printf.sprintf "Wild RNG: a %s (catch rate under %d) is not caught." s
           min_catch_rate);
      None
  | Some _ | None -> Some (spore_policy ~ball)
