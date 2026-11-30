module S = Frlg_readers.Pc_screen
module D = Pc_deposit_steps

type look = {
  view : S.view;
  label : string option;
  species : string option;
  panel_empty : bool option;
  holds_item : bool option;
}

type holding = Nothing | Anything
type pick = { species : string option; holding : holding }

let any = { species = None; holding = Nothing }

let of_species ?(holding = Nothing) s =
  { species = Some (String.lowercase_ascii s); holding }

let named picks = List.filter_map (fun p -> p.species) picks

(* The Pokémon being taken: its species, the pick it is taken for, its slot
   in the walk. *)
type taking = { species : string; pick : pick; box : int; slot : int }

type phase =
  | Opening of { booted : bool; boot_looks : int; message_seen : bool }
  | Browsing of { box : int; slot : int; blank_looks : int }
      (** The hand on this slot of the walk (0..29) in this box of {!boxes}. *)
  | Turning of { presses : D.press list; box : int }
      (** On the way to this box of {!boxes}: these presses still to go. *)
  | Choosing of { taking : taking; menu_looks : int }
      (** A on the slot: its menu is coming. *)
  | Withdrawing of taking  (** A on WITHDRAW. *)
  | Leaving of { overworld_seen : bool }

type t = {
  phase : phase;
  others : int;
  remaining : pick list;  (** What is still to be taken, in the order asked. *)
  taken : string list;  (** The species withdrawn, newest first. *)
}

let withdraw_row = "WITHDRAW POKéMON"
let mon_withdraw_row = "WITHDRAW"
let columns = 6
let box_slots = 30
let first_looks = 240
let more_looks = 40
let max_looks n = first_looks + (more_looks * max 0 (n - 1))

(* Looks at a slot whose panel shows something but no species, before the
   hand moves on: the panel may still be drawing. *)
let blank_reads = 2

(* Looks at a Pokémon's menu before its cursor and first row read: the first
   frame of the menu did not on mGBA (2026-11-25). *)
let menu_reads = 3

let start_for remaining =
  {
    phase = Opening { booted = false; boot_looks = 0; message_seen = false };
    others = 0;
    remaining;
    taken = [];
  }

let start = start_for [ any ]
let start_for_all picks = start_for picks
let start_for_species species = start_for_all [ of_species species ]
let withdrawn t = List.rev t.taken
let go t phase (press : D.press) = ({ t with phase }, press)

(* B on a message only at the second look in a row: one still printing can
   have a menu right behind it ("Which PC should be accessed?", pokefirered
   pc.inc: message, waitmessage, then the list), and a B that lands as the
   list opens cancels it and turns the PC off (#244, console B,
   2026-11-25). *)
let on_message t ~message_seen =
  let open_state seen =
    Opening { booted = true; boot_looks = D.boot_reads; message_seen = seen }
  in
  if message_seen then go t (open_state false) B
  else go t (open_state true) Wait

let opening t ~booted ~boot_looks ~message_seen (l : look) : t * D.press =
  let clear =
    { t with phase = Opening { booted; boot_looks; message_seen = false } }
  in
  let label_is s = l.label = Some s in
  match (l.view.screen, l.view.cursor) with
  | Overworld, _ when not booted ->
      go clear (Opening { booted = true; boot_looks; message_seen = false }) A
  | Overworld, _ when boot_looks + 1 < D.boot_reads ->
      go clear
        (Opening { booted; boot_looks = boot_looks + 1; message_seen = false })
        Wait
  | Overworld, _ -> (clear, Fail "the overworld came back before the withdraw")
  | Text, _ -> on_message t ~message_seen
  | Pc_list, Some 0 when List.exists label_is D.pc_list_tops -> (clear, A)
  | Pc_list, Some _ -> (clear, Up)
  | Pc_list, None -> (clear, Fail "the PC list's cursor did not read")
  | Storage_menu, Some 0 when label_is withdraw_row ->
      go clear (Browsing { box = 0; slot = 0; blank_looks = 0 }) A
  | Storage_menu, Some 0 ->
      (clear, Fail "the storage menu's row 1 did not read as WITHDRAW")
  | Storage_menu, Some _ -> (clear, Up)
  | Storage_menu, None -> (clear, Fail "the storage menu's cursor did not read")
  | (Box_grid | Party_panel | Mon_menu | Box_chooser | Yes_no), _ ->
      (clear, Fail "a box screen before WITHDRAW POKéMON")
  | Other, _ -> (t, Wait)

(* The walk's slot [k] in the box: RIGHT along even rows, LEFT along odd ones,
   DOWN at a row's end. *)
let move_from k : D.press =
  if (k + 1) mod columns = 0 then Down
  else if k / columns mod 2 = 0 then Right
  else Left

(* The Pokémon PKMN DATA shows, holding an item or not, is what this pick
   asks for. *)
let takes species ~holds (p : pick) =
  (match p.species with None -> true | Some w -> w = species)
  && match p.holding with Nothing -> not holds | Anything -> true

(* The first of what is still to be taken that this Pokémon is. *)
let wanted t species ~holds = List.find_opt (takes species ~holds) t.remaining

(* [pick] taken: [species] withdrawn for it. *)
let take t pick species =
  let rec drop = function
    | [] -> []
    | p :: rest when p = pick -> rest
    | p :: rest -> p :: drop rest
  in
  { t with remaining = drop t.remaining; taken = species :: t.taken }

(* A box screen with a Pokémon's data can read as the overworld (Pc_box). *)
let on_box_screen (l : look) =
  match l.view.screen with Box_grid | Overworld -> true | _ -> false

(* The boxes searched, in order: the one the PC opens on, the one before it,
   the one after it. *)
let boxes =
  [ "the box the PC opened on"; "the box before it"; "the box after it" ]

let none_found t =
  let what =
    match List.find_map (fun (p : pick) -> p.species) t.remaining with
    | Some s -> s
    | None -> "Pokemon"
  in
  Printf.sprintf "no %s holding nothing in %s" what (String.concat ", " boxes)

let rows = box_slots / columns

(* From the walk's last slot to the next box's first: UP a row at a time to
   the box title, LEFT or RIGHT there for each box over, DOWN back into the
   box (pokefirered puts the hand on slot 2), LEFT twice to slot 0. *)
let box_change scrolls : D.press list =
  List.init rows (fun _ -> D.Up) @ scrolls @ [ D.Down; D.Left; D.Left ]

(* Presses one press of [presses] (never empty), the last one into the walk
   of [box] from its first slot. *)
let turn t ~box = function
  | [ p ] -> go t (Browsing { box; slot = 0; blank_looks = 0 }) p
  | p :: rest -> go t (Turning { presses = rest; box }) p
  | [] -> go t (Browsing { box; slot = 0; blank_looks = 0 }) Wait

(* The hand on the box's last slot of its walk: on to the next box, or out
   of boxes. *)
let end_of_box t ~box =
  match box with
  | 0 -> turn t ~box:1 (box_change [ Box_left ])
  | 1 -> turn t ~box:2 (box_change [ Box_right; Box_right ])
  | _ -> (t, D.Fail (none_found t))

let next_slot t ~box slot =
  if slot + 1 >= box_slots then end_of_box t ~box
  else
    go t (Browsing { box; slot = slot + 1; blank_looks = 0 }) (move_from slot)

(* On the way to the next box: each press waits for the box screen, as the
   walk does. *)
let turning t ~presses ~box (l : look) : t * D.press =
  if on_box_screen l then turn t ~box presses else (t, Wait)

let browsing t ~box ~slot ~blank_looks (l : look) : t * D.press =
  let pick species =
    match l.holds_item with
    | None -> None
    | Some holds -> Option.map (fun p -> (species, p)) (wanted t species ~holds)
  in
  match (Option.bind l.species pick, l.species, l.holds_item) with
  | _ when not (on_box_screen l) -> (t, Wait)
  | Some (species, pick), _, Some _ ->
      go t
        (Choosing { taking = { species; pick; box; slot }; menu_looks = 0 })
        A
  | _, Some _, Some _ -> next_slot t ~box slot
  | _ when l.panel_empty <> Some true && blank_looks + 1 < blank_reads ->
      go t (Browsing { box; slot; blank_looks = blank_looks + 1 }) Wait
  | _ -> next_slot t ~box slot

let choosing t ~taking ~menu_looks (l : look) : t * D.press =
  match (l.view.screen, l.view.cursor) with
  | Mon_menu, Some 0 when l.label = Some mon_withdraw_row ->
      go t (Withdrawing taking) A
  | Mon_menu, Some _ when l.label <> None ->
      (t, Fail "the Pokemon's menu is not on WITHDRAW")
  | Mon_menu, _ when menu_looks + 1 < menu_reads ->
      go t (Choosing { taking; menu_looks = menu_looks + 1 }) Wait
  | Mon_menu, _ -> (t, Fail "the Pokemon's menu is not on WITHDRAW")
  | Text, _ -> (t, Fail "a message instead of the Pokemon's menu")
  | _ -> (t, Wait)

(* The slot emptied: out when nothing is left to take, else a wait (the
   party panel's slide may still take no D-pad) and the walk on from this
   slot. *)
let withdrawn_from t { species; pick; box; slot } : t * D.press =
  let t = take t pick species in
  if t.remaining = [] then go t (Leaving { overworld_seen = false }) B
  else go t (Browsing { box; slot; blank_looks = 0 }) Wait

let withdrawing t taking (l : look) : t * D.press =
  match l.view.screen with
  | Text -> (t, Fail "a message after WITHDRAW (the party is full?)")
  | (Box_grid | Overworld) when l.species = None && l.panel_empty = Some true ->
      withdrawn_from t taking
  | _ -> (t, Wait)

let leaving t ~overworld_seen (l : look) : t * D.press =
  match l.view.screen with
  | Overworld when overworld_seen -> (t, Done)
  | Overworld -> go t (Leaving { overworld_seen = true }) Wait
  | Other -> (t, Wait)
  | _ -> go t (Leaving { overworld_seen = false }) B

let on_screen t (l : look) =
  match t.phase with
  | Opening { booted; boot_looks; message_seen } ->
      opening t ~booted ~boot_looks ~message_seen l
  | Browsing { box; slot; blank_looks } -> browsing t ~box ~slot ~blank_looks l
  | Turning { presses; box } -> turning t ~presses ~box l
  | Choosing { taking; menu_looks } -> choosing t ~taking ~menu_looks l
  | Withdrawing taking -> withdrawing t taking l
  | Leaving { overworld_seen } -> leaving t ~overworld_seen l

let next t (l : look) =
  match l.view.screen with
  | Other when t.others + 1 >= D.max_others ->
      ( t,
        D.Fail (Printf.sprintf "no PC screen settled in %d looks" D.max_others)
      )
  | Other -> ({ t with others = t.others + 1 }, D.Wait)
  | _ -> on_screen { t with others = 0 } l
