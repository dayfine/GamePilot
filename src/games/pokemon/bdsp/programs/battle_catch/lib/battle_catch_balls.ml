let lim = Battle_catch_ranges.lim
let int_opt = Battle_catch_ranges.int_opt
let ( let* ) = Result.bind

(* The [ball] option's values: "poke" is the Poké Ball, the others the
   capitalised word's Ball. *)
let ball_keys =
  [ "luxury"; "ultra"; "timer"; "dusk"; "premier"; "master" ]
  @ [ "great"; "poke"; "quick"; "dive"; "nest"; "net" ]

let display_name = function
  | "poke" -> Ok "Poké Ball"
  | key when List.mem key ball_keys -> Ok (String.capitalize_ascii key ^ " Ball")
  | other -> Error (Printf.sprintf "unknown ball %S" other)

let default_fallback_turn = 25
let default_fallback_steps = -6

let parse_fallback opts =
  let key =
    Option.value ~default:"none" (Run_options.find opts "fallback_ball")
  in
  let* steps =
    int_opt ~key:"fallback_ball_steps" ~default:default_fallback_steps
      ~min:(-lim.max_row) ~max:lim.max_row opts
  in
  if key = "none" then Ok (None, steps)
  else
    let* name = display_name key in
    let* turn =
      int_opt ~key:"fallback_turn" ~default:default_fallback_turn ~min:1
        ~max:lim.max_turns opts
    in
    Ok (Some (turn, name), steps)
