(* gamepilot ctl [--console ID] [--port N] [--owner LABEL] reload-game TILE
     [--boot-wait-ms MS] [--title-wait-ms MS]

   Reloads a Switch game from its last save in a single daemon session
   (Switch.Reload_game): closes the running game, starts TILE (1 the first HOME
   tile, 0 the cursor's), waits for boot to the title screen, presses A,
   waits for the save to load, and fails if HOME still shows. Runs under the input lease via
   Console_park_command.run_step. *)

let usage_line =
  "      | reload-game TILE [--boot-wait-ms 25000] [--title-wait-ms 22000]\n\
  \        (the Switch: close the running game, start TILE, wait for boot,\n\
  \        press A at the title screen, wait for the save to load; fails if\n\
  \        HOME still shows, a title screen is not told from the game)\n"

let parse_nonneg ~flag v =
  match int_of_string_opt v with
  | Some n when n >= 0 -> Ok n
  | _ -> Error ("ctl: reload-game: bad " ^ flag ^ " " ^ v)

let parse_tile v =
  match int_of_string_opt v with
  | Some n when n >= 0 -> Ok n
  | _ ->
      Error ("ctl: reload-game takes a tile, 1 the first (0 the cursor's): " ^ v)

let ( let* ) = Result.bind

let rec parse tile (timings : Switch.Reload_game.timings) = function
  | [] -> (
      match tile with
      | Some slot -> Ok (slot, timings)
      | None ->
          Error "ctl: reload-game takes a tile, 1 the first (0 the cursor's)")
  | "--boot-wait-ms" :: v :: rest ->
      let* boot_wait_ms = parse_nonneg ~flag:"--boot-wait-ms" v in
      parse tile { timings with boot_wait_ms } rest
  | "--title-wait-ms" :: v :: rest ->
      let* title_wait_ms = parse_nonneg ~flag:"--title-wait-ms" v in
      parse tile { timings with title_wait_ms } rest
  | (("--boot-wait-ms" | "--title-wait-ms") as flag) :: [] ->
      Error ("ctl: reload-game: " ^ flag ^ " needs a value")
  | flag :: _ when String.starts_with ~prefix:"--" flag ->
      Error ("ctl: reload-game: unknown argument " ^ flag)
  | v :: rest -> (
      match tile with
      | None ->
          let* slot = parse_tile v in
          parse (Some slot) timings rest
      | Some _ -> Error ("ctl: reload-game: unexpected argument " ^ v))

let main ~port ~owner args =
  let* game_slot, timings =
    parse None Switch.Reload_game.default_timings args
  in
  Ok
    (Console_park_command.run_step ~port ~owner ~name:"Reload game"
       (fun ~log ~picture ->
         Switch.Reload_game.run ~log ~picture ~game_slot ~timings ()))
