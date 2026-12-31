open Frlg_readers
module Steps = Pc_deposit_steps
module Text = Frlg_text

type target = Move_pokemon | Withdraw_item
type look = { pc : Steps.look; menu_top : string option; item_list : bool }
type game_steps = { look : target -> look; press : Steps.press -> unit }

type opening = {
  booted : bool;
  chosen : bool;
  message_seen : bool;
  overworld_seen : bool;
}

let opening =
  {
    booted = false;
    chosen = false;
    message_seen = false;
    overworld_seen = false;
  }

type next = Opened | Press of Steps.press * opening

(* MOVE POKéMON is the storage menu's third row. *)
let move_row = 2
let move_label = "MOVE POKéMON"

(* pokefirered pc.inc: the PC list's second row is the player's PC; player_pc.c
   opens its menu (ITEM STORAGE, MAILBOX, TURN OFF) and ITEM STORAGE's (WITHDRAW
   ITEM, DEPOSIT ITEM, CANCEL) with the cursor on the top row
   ([Task_DrawPlayerPcTopMenu], [Task_CreateItemStorageSubmenu]). *)
let player_pc_row = 1
let item_storage = "ITEM STORAGE"
let withdraw_item = "WITHDRAW ITEM"
let player_pc_menu_tops = [ item_storage; withdraw_item ]
let max_looks = 40

(* B on a message only when the look before, a wait earlier, read a message
   too: a message still printing can have a menu right behind it ("Which PC
   should be accessed?", pokefirered pc.inc: message, waitmessage, then the
   list), and a B that lands as the list opens cancels it and turns the PC
   off. As {!Pc_deposit} gives an overworld frame a second
   look. *)
let on_message o =
  if o.message_seen then Press (B, { o with message_seen = false })
  else Press (Wait, { o with message_seen = true })

(* The overworld after A went in at the PC: a frame between two menus, or a PC
   that a B on its last message turned off. A second look tells them apart;
   then A turns it on again. *)
let on_overworld o =
  if o.booted && not o.overworld_seen then
    Press (Wait, { o with message_seen = false; overworld_seen = true })
  else Press (A, { opening with booted = true })

let pc_top (l : Steps.look) =
  List.exists (fun t -> l.label = Some t) Steps.pc_list_tops

(* Toward the storage system, the PC list's top row. *)
let pc_list_next on (l : Steps.look) =
  match l.view.cursor with
  | Some 0 when pc_top l -> Press (A, on)
  | Some _ -> Press (Up, on)
  | None -> Press (Wait, on)

(* Toward MOVE POKéMON. *)
let storage_menu_next on (l : Steps.look) =
  match l.view.cursor with
  | Some c when c = move_row && l.label = Some move_label ->
      Press (A, { on with chosen = true })
  | Some c when c < move_row -> Press (Down, on)
  | Some _ -> Press (Up, on)
  | None -> Press (Wait, on)

(* Once MOVE POKéMON was chosen, a settled frame read as the overworld is the
   box screen with a Pokémon's data shown, and one read as the box chooser is a
   box with a yellow-green wallpaper (Savanna): nothing opens a chooser here. *)
let move_next o (l : Steps.look) =
  let on = { opening with booted = true; chosen = o.chosen } in
  match l.view.screen with
  | Box_grid -> Opened
  | (Overworld | Box_chooser) when o.chosen -> Opened
  | Overworld -> on_overworld o
  | Text -> on_message { o with booted = true; overworld_seen = false }
  | Pc_list -> pc_list_next on l
  | Storage_menu -> storage_menu_next on l
  | _ -> Press (Wait, on)

(* Toward the player's PC, from the PC list's row [r]. *)
let to_player_pc r : Steps.press =
  if r = player_pc_row then A else if r < player_pc_row then Down else Up

(* A [Text] screen on the way: a menu of the player's PC, or a message. *)
let withdraw_text o on = function
  | Some top when top = item_storage -> Press (A, on)
  | Some top when top = withdraw_item -> Press (A, { on with chosen = true })
  | _ when o.chosen -> Press (Wait, on)
  | _ -> on_message { o with booted = true; overworld_seen = false }

let withdraw_next o l =
  let on = { opening with booted = true; chosen = o.chosen } in
  match (l.pc.view.screen, l.pc.view.cursor) with
  | _ when l.item_list -> Opened
  | Overworld, _ when not o.chosen -> on_overworld o
  | Pc_list, Some r -> Press (to_player_pc r, on)
  | Storage_menu, _ -> Press (B, opening)
  | Text, _ -> withdraw_text o on l.menu_top
  | _ -> Press (Wait, on)

let open_next target o l =
  match target with
  | Move_pokemon -> move_next o l.pc
  | Withdraw_item -> withdraw_next o l

let leave_next (l : Steps.look) : Steps.press option =
  match l.view.screen with
  | Overworld -> None
  | Other -> Some Wait
  | _ -> Some B

let pc_fail why = Menu_input.fail "pc_box" why

let target_name = function
  | Move_pokemon -> "the box screen"
  | Withdraw_item -> "WITHDRAW ITEM's list"

let rec open_from ~log steps target o looks =
  if looks = 0 then pc_fail (target_name target ^ " did not open")
  else
    let l = steps.look target in
    log ("PC: " ^ Pc_screen.screen_name l.pc.view.screen ^ ".");
    match open_next target o l with
    | Opened -> log ("PC: " ^ target_name target ^ ".")
    | Press (p, o) ->
        steps.press p;
        open_from ~log steps target o (looks - 1)

let open_menu ~log steps target = open_from ~log steps target opening max_looks
let to_box_screen ~log steps = open_menu ~log steps Move_pokemon

let rec leave_from ~log steps looks =
  if looks = 0 then pc_fail "the overworld did not come back"
  else
    match leave_next (steps.look Move_pokemon).pc with
    | None -> log "PC: back on the overworld."
    | Some p ->
        steps.press p;
        leave_from ~log steps (looks - 1)

let leave ~log steps =
  steps.press B;
  leave_from ~log steps max_looks

let menu_top () =
  match
    Text.Line_reading.read (Text_data.glyphs ())
      (Text.Item_pc_lines.menu_row 0)
      player_pc_menu_tops
  with
  | Ok (Read { text; _ }) -> Some text
  | Ok (No_match _) | Error _ -> None

let item_list_shown () =
  match Effects.read () with
  | Some m -> Item_pc_screen.shown m = Some true
  | None -> false

let same_place (a : look) (b : look) =
  a.pc.view = b.pc.view && a.menu_top = b.menu_top && a.item_list = b.item_list

let max_settle_looks = 8

let settled ~wait read =
  let rec go last left =
    wait ();
    let l = read () in
    if left = 0 || same_place last l then l else go l (left - 1)
  in
  wait ();
  go (read ()) max_settle_looks

let read_look target =
  let pc = Pc_deposit.look () in
  match target with
  | Move_pokemon -> { pc; menu_top = None; item_list = false }
  | Withdraw_item ->
      {
        pc;
        menu_top = (if pc.view.screen = Text then menu_top () else None);
        item_list = item_list_shown ();
      }

(* On a loaded machine a press shows on the frames up to 2 s late, and a DOWN
   sent again from such a frame puts the next A on BILL'S PC. Item storage's walk
   has no box to look at after a wrong A, so it waits this long before each of
   its two looks. *)
let settle_ms = 1000

let look target =
  let read () = read_look target in
  match target with
  | Move_pokemon -> read ()
  | Withdraw_item ->
      settled ~wait:(fun () -> Switch.Switch_presses.wait settle_ms) read

let screen_game_steps = { look; press = Pc_deposit.press }
