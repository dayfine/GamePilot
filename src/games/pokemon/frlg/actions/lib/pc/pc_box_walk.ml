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

let opening ~booted ~boot_looks ~message_seen (l : look) : walk * D.press =
  let clear = Opening { booted; boot_looks; message_seen = false } in
  let label_is s = l.label = Some s in
  match (l.view.screen, l.view.cursor) with
  | Overworld, _ when not booted ->
      (Opening { booted = true; boot_looks; message_seen = false }, A)
  | Overworld, _ when boot_looks + 1 < D.boot_reads ->
      ( Opening { booted; boot_looks = boot_looks + 1; message_seen = false },
        Wait )
  | Overworld, _ -> (clear, Fail "the overworld came back before the withdraw")
  | Text, _ -> on_message ~message_seen
  | Pc_list, Some 0 when List.exists label_is D.pc_list_tops -> (clear, A)
  | Pc_list, Some _ -> (clear, Up)
  | Pc_list, None -> (clear, Fail "the PC list's cursor did not read")
  | Storage_menu, Some 0 when label_is withdraw_row ->
      (Browsing { box = 0; slot = 0; blank_looks = 0 }, A)
  | Storage_menu, Some 0 ->
      (clear, Fail "the storage menu's row 1 did not read as WITHDRAW")
  | Storage_menu, Some _ -> (clear, Up)
  | Storage_menu, None -> (clear, Fail "the storage menu's cursor did not read")
  | (Box_grid | Party_panel | Mon_menu | Box_chooser | Yes_no), _ ->
      (clear, Fail "a box screen before WITHDRAW POKéMON")
  | Other, _ -> (Opening { booted; boot_looks; message_seen }, Wait)

(* The walk's slot [k] in the box: RIGHT along even rows, LEFT along odd ones,
   DOWN at a row's end. *)
let move_from k : D.press =
  if (k + 1) mod columns = 0 then Down
  else if k / columns mod 2 = 0 then Right
  else Left

(* A box screen with a Pokémon's data can read as the overworld (Pc_box), and
   one with the yellow Savanna wallpaper (Box 4's default) as the box chooser,
   which this walk never opens. *)
let on_box_screen (l : look) =
  match l.view.screen with
  | Box_grid | Overworld | Box_chooser -> true
  | _ -> false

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
