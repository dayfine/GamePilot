type title = { name : string; shows : Effects.measurements -> bool }

type game_steps = {
  on_home : unit -> bool;
  light_home : unit -> (unit, string) result;
  game_open : unit -> (bool, string) result;
  back_to_open_game : unit -> (unit, string) result;
  go_home : unit -> (unit, string) result;
  running_title : unit -> string option;
  back_to_game : unit -> (unit, string) result;
  log : string -> unit;
}

let ( let* ) = Result.bind

let other_game ~name other =
  Printf.sprintf
    "the console runs %s, not %s: start %s (its save at the checkpoint's \
     start) and run again"
    other name name

let no_known_title ~name =
  "no known game's title shows over the running game's tile on HOME: cannot \
   tell that the console runs " ^ name

let mismatch ~name = function
  | Some other -> other_game ~name other
  | None -> no_known_title ~name

let check_from_game steps ~name =
  let* () = steps.go_home () in
  let running = steps.running_title () in
  let back = steps.back_to_game () in
  match running with
  | Some n when n = name ->
      steps.log ("[Game] " ^ name ^ " runs.");
      back
  | _ ->
      let why = mismatch ~name running in
      steps.log ("[Game] " ^ why);
      Error
        (match back with
        | Ok () -> why
        | Error e -> why ^ "; back to the game: " ^ e)

(* HOME writes a closed game's title too, so from HOME a title says only where
   the cursor is. *)
let mismatch_on_home ~name = function
  | Some other ->
      Printf.sprintf
        "HOME's cursor is on %s, not %s: start %s (its save at the \
         checkpoint's start) and run again"
        other name name
  | None ->
      "no known game's title shows over the cursor's tile on HOME: cannot tell \
       that it is " ^ name

let none_open ~name =
  Printf.sprintf
    "no game is open on HOME: start %s (its save at the checkpoint's start) \
     and run again"
    name

(* Nothing is resumed until the title and the popup have both been seen, so a
   refused run leaves the console on HOME, where no wild Pokémon walks. *)
let check_from_home steps ~name =
  let* () = steps.light_home () in
  match steps.running_title () with
  | Some n when n = name ->
      let* is_open = steps.game_open () in
      if is_open then (
        steps.log ("[Game] " ^ name ^ " runs.");
        steps.back_to_open_game ())
      else Error (none_open ~name)
  | other -> Error (mismatch_on_home ~name other)

let logged_error steps r =
  Result.iter_error (fun e -> steps.log ("[Game] " ^ e)) r;
  r

let check steps ~name =
  if steps.on_home () then logged_error steps (check_from_home steps ~name)
  else check_from_game steps ~name

let title_wait_ms = 2000

let running_title titles () =
  let shown m = List.find_opt (fun t -> t.shows m) titles in
  match
    Effects.await ~timeout_ms:title_wait_ms (fun m -> Option.is_some (shown m))
  with
  | Holds m -> Option.map (fun t -> t.name) (shown m)
  | Timeout -> None

module Home = Home_screen

let game_open ~picture ~tile () =
  Effects.with_probes
    (Home.probes ~picture tile @ Close_game_popup.probes ~picture)
    Open_tile.under_cursor

let shows_home () =
  match Effects.read () with
  | None -> false
  | Some m -> Home.read m <> Home.Elsewhere

let back_to_open_game ~log ~picture tile () =
  Result.bind (Console_park.resume_suspended ~log ~picture tile) (function
    | Resumed | Already_in_game -> Ok ()
    | Launched -> Error "the game was not open: A on HOME started it anew")

let live_game_steps ~log ~picture ~tile titles =
  {
    on_home = shows_home;
    light_home = (fun () -> Console_park.light_home ~log ~picture tile);
    game_open = game_open ~picture ~tile;
    back_to_open_game = back_to_open_game ~log ~picture tile;
    go_home = (fun () -> Console_park.park ~log ~picture tile);
    running_title = running_title titles;
    back_to_game =
      (fun () ->
        Result.map ignore (Console_park.resume_on_cursor ~log ~picture tile));
    log;
  }
