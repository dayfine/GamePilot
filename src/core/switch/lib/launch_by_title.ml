let home_walk : Home_title.walk =
  {
    first = { button = Home; hold_ms = 160; cooldown_ms = 960 };
    next = { button = Right; hold_ms = 80; cooldown_ms = 500 };
    tiles = 8;
  }

type game = {
  title : string;
  short_name : string;
  tile_color : Home_screen.tile_color;
  title_shows : Effects.measurements -> bool;
}

let ( let* ) = Result.bind

let title_shows game () =
  Option.fold ~none:false ~some:game.title_shows (Fresh_frame.read ())

let find_tile ~log game =
  Result.map_error
    (fun e -> e ^ ": play it once so its tile moves to the front")
    (Home_title.find_tile
       { title_shows = title_shows game; press = Timed_press.press; log }
       home_walk ~name:game.title)

let launch ~log ~log_prefix ~picture game () =
  log (log_prefix ^ ": closing the running game, if any.");
  let* () = Game_entry.close_game ~log ~picture game.tile_color in
  let* tile = find_tile ~log game in
  log
    (Printf.sprintf "%s: launching %s, HOME's tile %d." log_prefix
       game.short_name tile);
  (* Slot 0: the cursor stays on the game's tile. *)
  Game_entry.start_game ~log ~picture ~game_slot:0 ~user_slot:0 game.tile_color
