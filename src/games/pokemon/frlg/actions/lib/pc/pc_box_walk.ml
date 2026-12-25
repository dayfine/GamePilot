module S = Frlg_readers.Pc_screen
module D = Pc_deposit_steps

type look = {
  view : S.view;
  label : string option;
  species : string option;
  panel_empty : bool option;
  holds_item : bool option;
}

type walk =
  | Opening of { booted : bool; boot_looks : int; message_seen : bool }
  | Browsing of { box : int; slot : int; blank_looks : int }
  | Turning of { presses : D.press list; box : int }

type slot_read =
  | Off_screen
  | Shows of { species : string; holds : bool }
  | Look_again of walk
  | Passed

type moved = Moved of walk * D.press | Out_of_boxes

let withdraw_row = "WITHDRAW POKéMON"

type storage_row = { row : int; label : string }

let withdraw = { row = 0; label = withdraw_row }
let move = { row = 2; label = "MOVE POKéMON" }
let columns = 6
let box_slots = 30
let total_boxes = 14

let slot_position k =
  let row = k / columns and col = k mod columns in
  let c = if row mod 2 = 0 then col else columns - 1 - col in
  (row * columns) + c

(* The most presses a box change takes: START, RIGHT twice, DOWN, LEFT
   twice. *)
let box_change_presses = 6

(* Looks at a slot whose panel shows something but no species, before the
   hand moves on: the panel may still be drawing. *)
let blank_reads = 2

(* Looks at a Pokémon's menu before its cursor and first row read: its first
   frame may not. *)
let menu_reads = 3
let start = Opening { booted = false; boot_looks = 0; message_seen = false }

(* B on a message only at the second look in a row: one still printing can
   have a menu right behind it ("Which PC should be accessed?", pokefirered
   pc.inc: message, waitmessage, then the list), and a B that lands as the
   list opens cancels it and turns the PC off. *)
let on_message ~message_seen =
  let open_state seen =
    Opening { booted = true; boot_looks = D.boot_reads; message_seen = seen }
  in
  if message_seen then (open_state false, D.B) else (open_state true, D.Wait)

let unread_row ~into row =
  D.Fail
    (Printf.sprintf "the storage menu's row %d did not read as %s" (row + 1)
       into.label)

(* To [into]'s row of the storage menu, and A on it once its label reads. *)
let choose_row ~into ~stay (l : look) : walk * D.press =
  match l.view.cursor with
  | Some r when r < into.row -> (stay, Down)
  | Some r when r > into.row -> (stay, Up)
  | Some _ when l.label = Some into.label ->
      (Browsing { box = 0; slot = 0; blank_looks = 0 }, A)
  | Some r -> (stay, unread_row ~into r)
  | None -> (stay, Fail "the storage menu's cursor did not read")

(* A on the overworld, once; then the PC boots behind it. *)
let on_overworld ~into ~booted ~boot_looks ~stay : walk * D.press =
  if not booted then
    (Opening { booted = true; boot_looks; message_seen = false }, A)
  else if boot_looks + 1 < D.boot_reads then
    (Opening { booted; boot_looks = boot_looks + 1; message_seen = false }, Wait)
  else (stay, Fail ("the overworld came back before " ^ into.label))

(* Up to the PC list's top row, and A on it once it reads as the storage's. *)
let on_pc_list ~stay (l : look) : walk * D.press =
  let on_top = List.exists (fun s -> l.label = Some s) D.pc_list_tops in
  match l.view.cursor with
  | Some 0 when on_top -> (stay, A)
  | Some _ -> (stay, Up)
  | None -> (stay, Fail "the PC list's cursor did not read")

let opening ~into ~booted ~boot_looks ~message_seen (l : look) : walk * D.press
    =
  let stay = Opening { booted; boot_looks; message_seen = false } in
  match l.view.screen with
  | Overworld -> on_overworld ~into ~booted ~boot_looks ~stay
  | Text -> on_message ~message_seen
  | Pc_list -> on_pc_list ~stay l
  | Storage_menu -> choose_row ~into ~stay l
  | Box_grid | Party_panel | Mon_menu | Box_chooser | Yes_no ->
      (stay, Fail ("a box screen before " ^ into.label))
  | Other -> (Opening { booted; boot_looks; message_seen }, Wait)

(* The walk's slot [k] in the box: RIGHT along even rows, LEFT along odd ones,
   DOWN at a row's end. *)
let move_from k : D.press =
  if (k + 1) mod columns = 0 then Down
  else if k / columns mod 2 = 0 then Right
  else Left

(* A box screen with a Pokémon's data can read as the overworld (Pc_box). *)
let on_box_screen (l : look) =
  match l.view.screen with Box_grid | Overworld -> true | _ -> false

(* From the walk's last slot to the next box's first: START to the box title
   (from a slot or the buttons alike, [HandleInput_InBox_Normal]), LEFT or
   RIGHT there for each box over ([HandleInput_BoxTitle]: L and R scroll only
   in Button Mode LR), DOWN back into the box (slot 2), LEFT twice to slot 0. *)
let box_change scrolls : D.press list =
  (D.Box_title :: scrolls) @ [ D.Down; D.Left; D.Left ]

(* Presses one press of [presses] (never empty), the last one into the walk
   of [box] from its first slot. *)
let turn ~box = function
  | [ p ] -> (Browsing { box; slot = 0; blank_looks = 0 }, p)
  | p :: rest -> (Turning { presses = rest; box }, p)
  | [] -> (Browsing { box; slot = 0; blank_looks = 0 }, D.Wait)

let next_slot ~scrolls ~box slot =
  if slot + 1 < box_slots then
    Moved (Browsing { box; slot = slot + 1; blank_looks = 0 }, move_from slot)
  else
    match scrolls box with
    | Some s ->
        let w, p = turn ~box:(box + 1) (box_change s) in
        Moved (w, p)
    | None -> Out_of_boxes

(* On the way to the next box: each press waits for the box screen, as the
   walk does. *)
let turning ~presses ~box (l : look) =
  if on_box_screen l then turn ~box presses
  else (Turning { presses; box }, D.Wait)

let read_slot ~box ~slot ~blank_looks (l : look) =
  match (l.species, l.holds_item) with
  | _ when not (on_box_screen l) -> Off_screen
  | Some species, Some holds -> Shows { species; holds }
  | _ when l.panel_empty <> Some true && blank_looks + 1 < blank_reads ->
      Look_again (Browsing { box; slot; blank_looks = blank_looks + 1 })
  | _ -> Passed
