module S = Frlg_readers.Pc_screen

type press =
  | A
  | B
  | Up
  | Down
  | Left
  | Right
  | Box_title
  | Box_left
  | Box_right
  | Wait
  | Done
  | Fail of string

type boot = { booted : bool; boot_looks : int; message_seen : bool }

type look = {
  view : S.view;
  label : string option;
  species : string option;
  panel_empty : bool option;
  holds_item : bool option;
}

type walk =
  | Opening of boot
  | Browsing of { box : int; slot : int; blank_looks : int }
  | Turning of { presses : press list; box : int }

type slot_read =
  | Off_screen
  | Shows of { species : string; holds : bool }
  | Look_again of walk
  | Passed

type moved = Moved of walk * press | Out_of_boxes

let pc_list_tops = [ "SOMEONE'S PC"; "BILL'S PC" ]
let boot_reads = 4
let grid_reads = 6
let boot_start = { booted = false; boot_looks = 0; message_seen = false }
let withdraw_row = "WITHDRAW POKéMON"
let columns = 6
let box_slots = 30
let total_boxes = 14

let slot_position k =
  let row = k / columns and col = k mod columns in
  let c = if row mod 2 = 0 then col else columns - 1 - col in
  (row * columns) + c

let box_change_presses = 6
let blank_reads = 2
let menu_reads = 3
let start = Opening boot_start

let boot_overworld ?fail_before (b : boot) =
  let step ?(boot_looks = b.boot_looks) ?(booted = b.booted) p =
    `Step ({ booted; boot_looks; message_seen = false }, p)
  in
  match fail_before with
  | _ when not b.booted -> step ~booted:true ~boot_looks:0 A
  | None when b.boot_looks = 0 -> step ~boot_looks:1 Wait
  | None -> step ~booted:true ~boot_looks:0 A
  | Some _ when b.boot_looks + 1 < boot_reads ->
      step ~boot_looks:(b.boot_looks + 1) Wait
  | Some w -> step (Fail ("the overworld came back before the " ^ w))

let pc_list_press ~retry cursor label =
  let top = List.exists (fun l -> label = Some l) pc_list_tops in
  match (cursor, top) with
  | Some c, _ when c > 0 -> Up
  | Some _, true -> A
  | None, true when not retry -> A
  | _ ->
      if not retry then
        Fail "the PC list's top row did not read as a storage PC"
      else if cursor = None then Wait
      else Up

let storage_menu_step ~row ~label ~mismatch clear cursor seen =
  match cursor with
  | Some c when c = row && seen = Some label -> `Chosen
  | Some c when c <> row -> `Step (clear, if c < row then Down else Up)
  | Some _ -> `Step (clear, Option.value ~default:Up mismatch)
  | None when mismatch = None -> `Step (clear, Wait)
  | None -> `Step (clear, Fail "the storage menu's cursor did not read")

(* B on a message only at the second look: a printing message can have the PC
   list right behind it (pokefirered pc.inc), and an early B turns the PC off. *)
let open_storage ~row ~label ?fail_before ?mismatch (b : boot) (view : S.view)
    seen =
  let retry = fail_before = None in
  let clear =
    if retry then { boot_start with booted = true }
    else { b with message_seen = false }
  in
  match view.screen with
  | Overworld -> boot_overworld ?fail_before b
  | Text ->
      let m, p = if b.message_seen then (false, B) else (true, Wait) in
      let boot_looks = if retry then 0 else boot_reads in
      `Step ({ booted = true; boot_looks; message_seen = m }, p)
  | Pc_list -> `Step (clear, pc_list_press ~retry view.cursor seen)
  | Storage_menu ->
      storage_menu_step ~row ~label ~mismatch clear view.cursor seen
  | _ -> `Outside

let opening boot (l : look) : walk * press =
  let mismatch = Fail "the storage menu's row 1 did not read as WITHDRAW" in
  match
    open_storage ~row:0 ~label:withdraw_row ~fail_before:"withdraw" ~mismatch
      boot l.view l.label
  with
  | `Chosen -> (Browsing { box = 0; slot = 0; blank_looks = 0 }, A)
  | `Step (b, p) -> (Opening b, p)
  | `Outside when l.view.screen = Other -> (Opening boot, Wait)
  | `Outside ->
      ( Opening { boot with message_seen = false },
        Fail "a box screen before WITHDRAW POKéMON" )

let leave_step ~overworld_seen (screen : S.screen) =
  match screen with
  | Overworld when overworld_seen -> (true, Done)
  | Overworld -> (true, Wait)
  | Other -> (overworld_seen, Wait)
  | _ -> (false, B)

let settle_grid_step ~last ~looks grid =
  match grid with
  | Some g when last = Some g -> `Settled (Some g)
  | _ when looks + 1 >= grid_reads -> `Settled None
  | _ -> `Again (grid, looks + 1)

let settle_grid read =
  let rec go last looks =
    match settle_grid_step ~last ~looks (read ()) with
    | `Settled g -> g
    | `Again (last, looks) -> go last looks
  in
  go None 0

(* The walk's slot [k] in the box: RIGHT along even rows, LEFT along odd ones,
   DOWN at a row's end. *)
let move_from k : press =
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
let box_change scrolls : press list =
  (Box_title :: scrolls) @ [ Down; Left; Left ]

(* Presses one press of [presses] (never empty), the last one into the walk
   of [box] from its first slot. *)
let turn ~box = function
  | [ p ] -> (Browsing { box; slot = 0; blank_looks = 0 }, p)
  | p :: rest -> (Turning { presses = rest; box }, p)
  | [] -> (Browsing { box; slot = 0; blank_looks = 0 }, Wait)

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
  if on_box_screen l then turn ~box presses else (Turning { presses; box }, Wait)

let read_slot ~box ~slot ~blank_looks (l : look) =
  match (l.species, l.holds_item) with
  | _ when not (on_box_screen l) -> Off_screen
  | Some species, Some holds -> Shows { species; holds }
  | _ when l.panel_empty <> Some true && blank_looks + 1 < blank_reads ->
      Look_again (Browsing { box; slot; blank_looks = blank_looks + 1 })
  | _ -> Passed
