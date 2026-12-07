module T = Switch.Timed_press
module G = Switch.Game_entry
module M = Home_menus

let ( let* ) = Result.bind
let read_ms = 3000

(* The scan: HOME to the first tile, then Right along the row,
   reading each tile's title for 1.5 s; up to 8 tiles. *)
let walk : Switch.Home_title.walk =
  {
    first = { button = Home; hold_ms = 100; cooldown_ms = 1000 };
    next = { button = Right; hold_ms = 80; cooldown_ms = 600 };
    tiles = 8;
  }

let title_read_ms = 1500

let title_shows () =
  match Effects.await ~timeout_ms:title_read_ms Home_tile.on_home_tile with
  | Holds _ -> true
  | Timeout -> false

let scan ~log =
  Switch.Home_title.find_tile
    { title_shows; press = T.press; log }
    walk ~name:"Pokémon HOME"

let find_tile ~log ~picture ~home_art ~home_title =
  let art = Effects.upload_template home_art in
  let title = Effects.upload_template home_title in
  let probes =
    Switch.Home_screen.probes ~picture Home_tile.tile_color
    @ Home_tile.probes ~art ~title
  in
  Effects.with_probes probes (fun () -> scan ~log)

let title_a : T.t = { button = A; hold_ms = 100; cooldown_ms = 3000 }
let menu_rounds = 30

(* Where HOME stops after its title: the main menu, or, when HOME resumes a
   session that was in the boxes, the game list straight away. A press of A on
   the game list would pick its first game, so neither screen gets one. *)
type landing = Main_menu | Game_list

let landing m =
  if M.main_menu m then Some Main_menu
  else if M.cursor_tile m <> None then Some Game_list
  else None

(* Until the main menu or the game list: a banner (logging in) is waited out,
   anything else (the title) gets A. *)
let to_main_menu ~log =
  let rec go n =
    match Effects.await ~timeout_ms:read_ms (fun m -> landing m <> None) with
    | Holds m when landing m = Some Game_list ->
        log "Pokémon HOME opened on its game list.";
        Ok Game_list
    | Holds _ ->
        log "Pokémon HOME's main menu.";
        Ok Main_menu
    | Timeout when n >= menu_rounds ->
        Error "Pokémon HOME's main menu did not show in 90 s"
    | Timeout ->
        let banner =
          Option.fold ~none:M.No_banner ~some:M.banner (Effects.read ())
        in
        if banner = M.No_banner then T.press title_a;
        go (n + 1)
  in
  go 0

let open_list : T.t = { button = A; hold_ms = 100; cooldown_ms = 3500 }
let list_ms = 10_000
let dpad button : T.t = { button; hold_ms = 80; cooldown_ms = 400 }

let steps n (forward, back) =
  T.times (abs n) (dpad (if n > 0 then forward else back))

let await_list () =
  match
    Effects.await ~timeout_ms:list_ms (fun m -> M.cursor_tile m <> None)
  with
  | Holds m -> Option.to_result ~none:"" (M.cursor_tile m)
  | Timeout -> Error "Pokémon HOME's game list did not show"

let tile_text (t : M.tile) =
  Printf.sprintf "row %d, column %d" (t.row + 1) (t.col + 1)

let no_icon m =
  Printf.sprintf "the game's icon is on no tile of HOME's game list (scores %s)"
    (String.concat " " (List.map (Printf.sprintf "%.3f") (M.icon_scores m)))

let game_tile () =
  match Effects.read () with
  | Some m -> Option.to_result ~none:(no_icon m) (M.game_tile m)
  | None -> Error "no frame"

let to_game ~log =
  let* cursor = await_list () in
  let* (game : M.tile) = game_tile () in
  T.press_all
    (steps (game.row - cursor.row) (Down, Up)
    @ steps (game.col - cursor.col) (Right, Left));
  match
    Effects.await ~timeout_ms:read_ms (fun m -> M.cursor_tile m = Some game)
  with
  | Holds _ ->
      log ("The game's tile: " ^ tile_text game ^ ".");
      Ok ()
  | Timeout ->
      Error ("the cursor did not reach the game's tile, " ^ tile_text game)

let connect : T.t list =
  [
    { button = A; hold_ms = 100; cooldown_ms = 2000 };
    { button = A; hold_ms = 100; cooldown_ms = 8000 };
  ]

let boxes_ms = 30_000
let menu_wait_ms = 10_000

let connect_game ~log =
  let* () = to_game ~log in
  T.press_all connect;
  match Effects.await ~timeout_ms:boxes_ms Box_view.shown with
  | Holds _ -> Ok (log "The boxes.")
  | Timeout -> Error "the box screen did not show after connecting the game"

let open_game_from_menu ~log =
  let* () =
    match Effects.await ~timeout_ms:menu_wait_ms M.main_menu with
    | Holds _ -> Ok ()
    | Timeout -> Error "Pokémon HOME's main menu did not show"
  in
  T.press open_list;
  connect_game ~log

let to_boxes ~log ~picture ~home_art ~home_title ~game_icon =
  let* () = G.close_game ~log ~picture Home_tile.tile_color in
  let* (_ : int) = find_tile ~log ~picture ~home_art ~home_title in
  (* The cursor is on HOME's tile: start the cursor's tile. *)
  let* () =
    G.start_game ~log ~picture ~game_slot:0 ~user_slot:0 Home_tile.tile_color
  in
  Effects.with_probes (M.probes ~game_icon) (fun () ->
      let* landed = to_main_menu ~log in
      match landed with
      | Main_menu -> open_game_from_menu ~log
      | Game_list -> connect_game ~log)
