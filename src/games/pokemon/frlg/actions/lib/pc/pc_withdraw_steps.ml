module D = Pc_deposit_steps
module W = Pc_box_walk

type look = W.look = {
  view : Frlg_readers.Pc_screen.view;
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
  | Walking of W.walk
      (** Opening the PC, the hand on a slot of a box of {!boxes} (0..29), or on
          the way to the next box. *)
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

let withdraw_row = W.withdraw_row
let mon_withdraw_row = "WITHDRAW"
let box_slots = W.box_slots

(* The opening, every slot of every box read twice, and each box change's
   presses waiting out a screen that does not settle. *)
let opening_looks = 240

let first_looks =
  opening_looks
  + (W.total_boxes * W.box_slots * W.blank_reads)
  + ((W.total_boxes - 1) * W.box_change_presses * D.max_others)

let more_looks = 40
let max_looks n = first_looks + (more_looks * max 0 (n - 1))

let start_for remaining =
  { phase = Walking W.start; others = 0; remaining; taken = [] }

let start = start_for [ any ]
let start_for_all picks = start_for picks
let start_for_species species = start_for_all [ of_species species ]
let withdrawn t = List.rev t.taken
let go t phase (press : D.press) = ({ t with phase }, press)
let walk t (w, p) = go t (Walking w) p

(* The Pokémon PKMN DATA shows, holding an item or not, is what this pick asks
   for. One holding an item is passed unless the pick takes [Anything]: Retro
   Mail given to it would ask to switch items. A box Pokémon holds no Mail
   ([BoxMonToMon] sets [MON_DATA_MAIL] to [MAIL_NONE] once withdrawn). *)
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

(* The boxes searched, in order: the one the PC opens on, the one before it,
   the one after it, then on to the right through the rest. *)
let boxes =
  [
    "the box the PC opened on";
    "the box before it";
    "the box after it";
    "the other 11";
  ]

let none_found t =
  let what =
    match List.find_map (fun (p : pick) -> p.species) t.remaining with
    | Some s -> s
    | None -> "Pokemon"
  in
  Printf.sprintf "no %s holding nothing in %s" what (String.concat ", " boxes)

(* The hand on the box's last slot of its walk: on to the next box (LEFT
   once from the first, RIGHT twice from the one before it, RIGHT once from
   each after it), or out of boxes once all 14 were walked: one deposited when
   its box was full lands in a later box. *)
let scrolls = function
  | 0 -> Some [ D.Box_left ]
  | 1 -> Some [ D.Box_right; D.Box_right ]
  | b when b + 1 < W.total_boxes -> Some [ D.Box_right ]
  | _ -> None

let next_slot t ~box slot =
  match W.next_slot ~scrolls ~box slot with
  | Moved (w, p) -> walk t (w, p)
  | Out_of_boxes -> (t, D.Fail (none_found t))

let shows t ~box ~slot species ~holds =
  match wanted t species ~holds with
  | Some pick ->
      go t
        (Choosing { taking = { species; pick; box; slot }; menu_looks = 0 })
        A
  | None -> next_slot t ~box slot

let browsing t ~box ~slot ~blank_looks (l : look) : t * D.press =
  match W.read_slot ~box ~slot ~blank_looks l with
  | Off_screen -> (t, Wait)
  | Shows { species; holds } -> shows t ~box ~slot species ~holds
  | Look_again w -> walk t (w, Wait)
  | Passed -> next_slot t ~box slot

let choosing t ~taking ~menu_looks (l : look) : t * D.press =
  match (l.view.screen, l.view.cursor) with
  | Mon_menu, Some 0 when l.label = Some mon_withdraw_row ->
      go t (Withdrawing taking) A
  | Mon_menu, Some _ when l.label <> None ->
      (t, Fail "the Pokemon's menu is not on WITHDRAW")
  | Mon_menu, _ when menu_looks + 1 < W.menu_reads ->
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
  else walk t (W.Browsing { box; slot; blank_looks = 0 }, Wait)

(* WITHDRAW moves it into the party's first free slot ([Task_WithdrawMon]);
   PKMN DATA blank again is the emptied slot. *)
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
  | Walking (Opening { booted; boot_looks; message_seen }) ->
      walk t (W.opening ~into:W.withdraw ~booted ~boot_looks ~message_seen l)
  | Walking (Browsing { box; slot; blank_looks }) ->
      browsing t ~box ~slot ~blank_looks l
  | Walking (Turning { presses; box }) -> walk t (W.turning ~presses ~box l)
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
