module T = Switch.Timed_press
module B = Box_view
module M = Home_menus

let ( let* ) = Result.bind

type templates = {
  home_art : string;
  home_title : string;
  game_icon : string;
  slash : string;
  digits : (int * string) list;
  no_entry_mark : string;
  no_entry_shield : string;
  refusal_text : string;
}

type on_failure = Stop_open | Quit_discard | Save_partial
type deposit = { moves : Box_moves.t list; on_failure : on_failure }
type mode = Look | Bank of deposit

type game_steps = {
  move : Box_moves.t -> (unit, Box_moves.move_error) result;
  save : unit -> (unit, string) result;
  close : unit -> (unit, string) result;
  log : string -> unit;
}

let upload (t : templates) : B.templates =
  {
    slash = Effects.upload_template t.slash;
    digits =
      List.map (fun (d, png) -> (d, Effects.upload_template png)) t.digits;
  }

let sync_probes (t : templates) =
  No_entry_mark.probes
    ~mark:(Effects.upload_template t.no_entry_mark)
    ~shield:(Effects.upload_template t.no_entry_shield)
  @ Home_message.probes (Effects.upload_template t.refusal_text)

let row_text m row =
  String.init B.columns (fun col ->
      if B.empty m { pane = Home_box; row; col } then '.' else 'x')

let pane_text m = String.concat "/" (List.init B.slot_rows (row_text m))

let look ~log =
  match Effects.read () with
  | None -> Error "no frame"
  | Some m ->
      log ("Box counter: " ^ B.counter_to_string m);
      log
        ("HOME box "
        ^ Option.fold ~none:"unread" ~some:string_of_int (B.number m)
        ^ ": " ^ pane_text m);
      log
        "Stopped on the boxes; nothing moved. Close Pokémon HOME without \
         saving (HOME, X).";
      Ok ()

(* + then A on "save and quit"; a warning over the save prompt is answered by
   this A. *)
let save_and_quit : T.t list =
  [
    { button = Start; hold_ms = 100; cooldown_ms = 1500 };
    { button = A; hold_ms = 100; cooldown_ms = 500 };
  ]

let save_ms = 90_000
let warning_gap_ms = 3000.
let dismiss : T.t = { button = A; hold_ms = 100; cooldown_ms = 3500 }
let accept_press : T.t = { button = A; hold_ms = 100; cooldown_ms = 300 }

(* While saving: what a frame shows that the save acts on. *)
type save_screen = Menu | Saved_banner | Saving_banner | Warning

type save_wait = {
  deadline : float;  (** daemon clock, ms *)
  next_a : float;  (** no A for a warning before this *)
  saving : bool;  (** the saving banner showed *)
}

(* The saved banner is one line under the message arrow. One line alone is not
   it: the saving banner types its first line about 0.1 s before its second,
   and the saved banner's arrow shows only once its line is typed. *)
let save_screen w (m : Effects.measurements) =
  if M.main_menu m then Some Menu
  else
    match (M.banner m, Home_message.shows_now m) with
    | M.One_line, true when w.saving -> Some Saved_banner
    | M.One_line, _ -> None
    | _, true -> if m.t_ms >= w.next_a then Some Warning else None
    | M.Two_lines, false when not w.saving -> Some Saving_banner
    | _ -> None

let save_timeout w =
  if w.saving then
    "Pokémon HOME showed neither the saved banner nor its main menu in 90 s; \
     left open, whether it saved is unknown"
  else
    "Pokémon HOME's saving banner did not show in 90 s; Pokémon HOME left \
     open, unsaved"

(* Until the saved banner or the main menu, 90 s at most; a warning gets one A
   every 3 s at most. *)
let await_screen w =
  let remaining = int_of_float (w.deadline -. Effects.now ()) in
  if remaining <= 0 then Effects.Timeout
  else Effects.await ~timeout_ms:remaining (fun m -> save_screen w m <> None)

let rec await_saved ~log w =
  match await_screen w with
  | Timeout -> Error (save_timeout w)
  | Holds m -> on_screen ~log w m (save_screen w m)

and on_screen ~log w m = function
  | Some Menu -> Ok (log "Saved.")
  | Some Saved_banner ->
      T.press dismiss;
      Ok (log "Saved.")
  | Some Saving_banner ->
      log "Saving.";
      await_saved ~log { w with saving = true }
  | Some Warning ->
      T.press accept_press;
      log (Home_message.accepted ~what:"while saving");
      await_saved ~log { w with next_a = m.t_ms +. warning_gap_ms }
  | None -> await_saved ~log w

let save ~log =
  T.press_all save_and_quit;
  let now = Effects.now () in
  await_saved ~log
    { deadline = now +. float_of_int save_ms; next_a = now; saving = false }

let close_with steps detail =
  let* () = steps.close () in
  Error detail

let save_partial_and_close steps ~moved ~total (err : Box_moves.move_error) =
  if err.holding then
    Error
      (err.message
     ^ "; cursor may hold a Pokémon, Pokémon HOME left open unsaved")
  else if moved = 0 then
    close_with steps (err.message ^ "; nothing moved, Pokémon HOME closed")
  else
    let* () = steps.save () in
    close_with steps
      (Printf.sprintf "saved %d of %d Pokémon before failure: %s" moved total
         err.message)

let finish_failed steps ~on_failure ~moved ~total (err : Box_moves.move_error) =
  match on_failure with
  | Stop_open -> Error err.message
  | Quit_discard ->
      close_with steps (err.message ^ "; Pokémon HOME closed, unsaved")
  | Save_partial -> save_partial_and_close steps ~moved ~total err

let run_deposit steps { moves; on_failure } =
  let total = List.length moves in
  let rec loop moved = function
    | [] ->
        let* () = if moved > 0 then steps.save () else Ok () in
        steps.close ()
    | move :: rest -> (
        match steps.move move with
        | Ok () -> loop (moved + 1) rest
        | Error err -> finish_failed steps ~on_failure ~moved ~total err)
  in
  loop 0 moves

let no_digits =
  "a box-number digit has no template yet; nothing moved, Pokémon HOME left \
   open"

let live_game_steps ~log ~picture : game_steps =
  {
    move = Box_moves.run ~log;
    save = (fun () -> save ~log);
    close =
      (fun () ->
        log "Closing Pokémon HOME.";
        Switch.Game_entry.close_game ~log ~picture Home_tile.tile_color);
    log;
  }

let bank_all ~log ~picture templates deposit =
  if B.complete templates then
    Effects.with_probes (Box_moves.cursor_probes deposit.moves) (fun () ->
        run_deposit (live_game_steps ~log ~picture) deposit)
  else Error no_digits

let on_boxes ~log ~picture templates = function
  | Look -> look ~log
  | Bank deposit -> bank_all ~log ~picture templates deposit

let launch_and_act ~log ~picture (t : templates) mode =
  let box_templates = upload t in
  let game_icon = Effects.upload_template t.game_icon in
  let on_menus () = on_boxes ~log ~picture box_templates mode in
  Effects.with_probes (B.probes box_templates) (fun () ->
      let* () =
        Home_launch.to_boxes ~log ~picture ~home_art:t.home_art
          ~home_title:t.home_title ~game_icon
      in
      Effects.with_probes (M.probes ~game_icon) on_menus)

let not_native =
  "Pokémon HOME is read on the whole frame: run the daemon with --viewport \
   native"

let run ~log ~picture (t : templates) mode =
  if not (Switch.Picture_box.native picture) then Error not_native
  else launch_and_act ~log ~picture t mode
