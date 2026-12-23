(* GamePilot's own: the fork (PokemonFRLG_EggRng.cpp) always saves on its
   commit rule and hatches a test egg after it. *)

module J = Json_field

let ( let* ) = Result.bind

(* The run's option [key], yes or no, before the plan's arg. *)
let yes_no ~where ~options ~default key args =
  match Run_options.find options key with
  | Some "yes" -> Ok true
  | Some "no" -> Ok false
  | Some other -> J.error "%s%s is %s, not yes or no" where key other
  | None -> J.bool_or ~where ~default key args

let decode ~where ~options args =
  let* save = yes_no ~where ~options ~default:true "held_save" args in
  let* check = yes_no ~where ~options ~default:false "held_check" args in
  Ok
    (match (save, check) with
    | false, _ -> Egg_held_phase_types.Log_only
    | true, true -> Save_and_check
    | true, false -> Save)
