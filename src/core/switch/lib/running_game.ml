type title = { name : string; shows : Effects.measurements -> bool }

type game_steps = {
  light_home : unit -> (unit, string) result;
  game_open : unit -> (bool, string) result;
  back_to_open_game : unit -> (unit, string) result;
  running_title : unit -> string option;
  log : string -> unit;
}

let ( let* ) = Result.bind

(* HOME writes a closed game's title too, so a title says only where the cursor
   is. *)
let mismatch ~name = function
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

(* The start may be a popup over HOME that reads as a game does. HOME leaves
   both, but A there enters or launches whatever tile the cursor is on: it is
   pressed only on the run's game, seen to be open. A refused run stays on HOME,
   where no wild Pokémon walks. *)
let checked steps ~name =
  let* () = steps.light_home () in
  match steps.running_title () with
  | Some n when n = name ->
      let* is_open = steps.game_open () in
      if is_open then (
        steps.log ("[Game] " ^ name ^ " runs.");
        steps.back_to_open_game ())
      else Error (none_open ~name)
  | other -> Error (mismatch ~name other)

let check steps ~name =
  let r = checked steps ~name in
  Result.iter_error (fun e -> steps.log ("[Game] " ^ e)) r;
  r

let title_wait_ms = 2000

let running_title titles () =
  let shown m = List.find_opt (fun t -> t.shows m) titles in
  match
    Effects.await ~timeout_ms:title_wait_ms (fun m -> Option.is_some (shown m))
  with
  | Holds m -> Option.map (fun t -> t.name) (shown m)
  | Timeout -> None

module Home = Home_screen

(* These two leave enough of HOME to be read as HOME, lit or dimmed, where a
   press meant for HOME would go to their button. *)
let dialog_over_home () =
  match Effects.read () with
  | Some m when Home.read m = Home.Elsewhere -> None
  | Some m when Check_online.shown m -> Some "the online check"
  | Some m when System_error_dialog.shown m -> Some "a system error"
  | Some _ | None -> None

let light_home ~log ~picture tile () =
  let dialog =
    Effects.with_probes
      (Home.probes ~picture tile
      @ Check_online.probes ~picture
      @ System_error_dialog.probes ~picture)
      dialog_over_home
  in
  match dialog with
  | Some what -> Error (what ^ " is over HOME: close it and run again")
  | None -> Console_park.light_home ~log ~picture tile

let game_open ~picture ~tile () =
  Effects.with_probes
    (Home.probes ~picture tile @ Close_game_popup.probes ~picture)
    Open_tile.under_cursor

let back_to_open_game ~log ~picture tile () =
  Result.bind (Console_park.resume_suspended ~log ~picture tile) (function
    | Resumed -> Ok ()
    | Already_in_game -> Error "HOME went away before A on the game's tile"
    | Launched -> Error "the game was not open: A on HOME started it anew")

let live_game_steps ~log ~picture ~tile titles =
  {
    light_home = light_home ~log ~picture tile;
    game_open = game_open ~picture ~tile;
    back_to_open_game = back_to_open_game ~log ~picture tile;
    running_title = running_title titles;
    log;
  }
