type title = { name : string; shows : Effects.measurements -> bool }

type game_steps = {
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

let check steps ~name =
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

let title_wait_ms = 2000

let running_title titles () =
  let shown m = List.find_opt (fun t -> t.shows m) titles in
  match
    Effects.await ~timeout_ms:title_wait_ms (fun m -> Option.is_some (shown m))
  with
  | Holds m -> Option.map (fun t -> t.name) (shown m)
  | Timeout -> None

let live_game_steps ~log ~picture ~tile titles =
  {
    go_home = (fun () -> Console_park.park ~log ~picture tile);
    running_title = running_title titles;
    back_to_game =
      (fun () ->
        Result.map ignore (Console_park.resume_on_cursor ~log ~picture tile));
    log;
  }
