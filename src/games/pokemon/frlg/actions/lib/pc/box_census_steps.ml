module W = Pc_box_walk
module D = Pc_deposit_steps

type summary = { species : string option; shiny : bool }
type look = { box : W.look; summary : summary option }

type entry = {
  box : int;
  walked : int;
  slot : int;
  position : int;
  species : string option;
  shiny : bool option;
}

(* The slot whose summary is being opened, and what PKMN DATA named there. *)
type at = { box : int; slot : int; panel : string option }

type phase =
  | Walking of W.walk
  | Choosing of { at : at; menu_looks : int; waits : int }
  | Reading of { at : at; looks : int; last : string option }
  | Returning of { box : int; slot : int; looks : int }
  | Leaving of { overworld_seen : bool }

type t = {
  phase : phase;
  others : int;
  check : string -> bool;
  summaries : int;  (** Summaries opened so far. *)
  entries : entry list;  (** Newest first. *)
}

let total_boxes = W.total_boxes
let summary_row = "SUMMARY"
let max_summary_looks = 12
let max_return_looks = 20

(* Looks for the Pokémon's menu to show after A, as for the way back. *)
let max_menu_waits = 20
let opening_looks = 240

(* A box change: its presses, each waiting out a screen that does not
   settle. *)
let box_change_looks = W.box_change_presses * D.max_others

(* A summary: its menu, DOWN and A, the summary's looks and the way back. *)
let summary_looks =
  max_menu_waits + W.menu_reads + 2 + max_summary_looks + max_return_looks

let max_looks t =
  opening_looks
  + (total_boxes * W.box_slots * W.blank_reads)
  + ((total_boxes - 1) * box_change_looks)
  + ((t.summaries + 1) * summary_looks)

let start ~check =
  { phase = Walking W.start; others = 0; check; summaries = 0; entries = [] }

let entries t = List.rev t.entries

let box t =
  match t.phase with
  | Walking (Browsing { box; _ }) -> Some box
  | Choosing { at; _ } | Reading { at; _ } -> Some at.box
  | Returning { box; _ } -> Some box
  | Walking (Opening _ | Turning _) | Leaving _ -> None

let go t phase (press : D.press) = ({ t with phase }, press)
let walk t (w, p) = go t (Walking w) p
let record t entry = { t with entries = entry :: t.entries }

(* RIGHT once on the title from each box to the next, 13 times, so all 14 are
   walked once (pokefirered [TOTAL_BOXES_COUNT]; the title wraps around). *)
let scrolls box = if box + 1 < total_boxes then Some [ D.Box_right ] else None

let next_slot t ~box slot =
  match W.next_slot ~scrolls ~box slot with
  | Moved (w, p) -> walk t (w, p)
  | Out_of_boxes -> go t (Leaving { overworld_seen = false }) B

let open_summary t at =
  go
    { t with summaries = t.summaries + 1 }
    (Choosing { at; menu_looks = 0; waits = 0 })
    A

let entry ~box ~slot ~species ~shiny =
  { box; walked = box; slot; position = W.slot_position slot; species; shiny }

let shows t ~box ~slot species =
  if t.check species then open_summary t { box; slot; panel = Some species }
  else
    next_slot
      (record t (entry ~box ~slot ~species:(Some species) ~shiny:None))
      ~box slot

(* Passed: an occupied slot PKMN DATA named no species for gets its summary
   when the box screen read as such (an egg). One whose panel turns the screen
   into no box screen at all (a glitch Pokémon's "?" and garbled name) is kept
   unread and not opened: its summary is no safe place. *)
let passed t ~box ~slot (l : W.look) =
  match (l.panel_empty, l.view.screen) with
  | Some false, Box_grid -> open_summary t { box; slot; panel = l.species }
  | Some false, _ ->
      next_slot
        (record t (entry ~box ~slot ~species:None ~shiny:None))
        ~box slot
  | _ -> next_slot t ~box slot

let browsing t ~box ~slot ~blank_looks (l : look) =
  match W.read_slot ~box ~slot ~blank_looks l.box with
  | Off_screen -> (t, D.Wait)
  | Shows { species; _ } -> shows t ~box ~slot species
  | Look_again w -> walk t (w, Wait)
  | Passed -> passed t ~box ~slot l.box

(* DOWN to SUMMARY: a box Pokémon's menu in WITHDRAW is WITHDRAW, SUMMARY,
   MARK, RELEASE, CANCEL (pokemon_storage_system_data.c, [SetMenuTextsForMon]). *)
let choosing t ~at ~menu_looks ~waits (l : look) =
  let b = l.box in
  match (b.view.screen, b.view.cursor, b.label) with
  | Mon_menu, Some 1, Some row when row = summary_row ->
      go t (Reading { at; looks = 0; last = None }) A
  | Mon_menu, Some 0, Some row when row = Pc_withdraw_steps.mon_withdraw_row ->
      (t, D.Down)
  | Mon_menu, _, Some _ -> (t, D.Fail "the Pokemon's menu is not on SUMMARY")
  | Mon_menu, _, None when menu_looks + 1 < W.menu_reads ->
      go t (Choosing { at; menu_looks = menu_looks + 1; waits }) Wait
  | Mon_menu, _, None -> (t, D.Fail "the Pokemon's menu did not read")
  | Text, _, _ -> (t, D.Fail "a message instead of the Pokemon's menu")
  | _ when waits + 1 >= max_menu_waits ->
      (t, D.Fail "the Pokemon's menu did not show")
  | _ -> go t (Choosing { at; menu_looks; waits = waits + 1 }) Wait

(* The summary's info page, read twice alike (or the last read once the looks
   run out): the entry, then B back to the box. *)
let reading t ~(at : at) ~looks ~last (l : look) =
  let done_ species shiny =
    let species = if species = None then at.panel else species in
    go
      (record t (entry ~box:at.box ~slot:at.slot ~species ~shiny))
      (Returning { box = at.box; slot = at.slot; looks = 0 })
      B
  in
  match l.summary with
  | Some s when s.species <> None && s.species = last ->
      done_ s.species (Some s.shiny)
  | Some s when looks + 1 >= max_summary_looks -> done_ s.species (Some s.shiny)
  | Some s -> go t (Reading { at; looks = looks + 1; last = s.species }) Wait
  | None when looks + 1 >= max_summary_looks -> done_ None None
  | None -> go t (Reading { at; looks = looks + 1; last }) Wait

(* B puts the hand back on the slot last viewed
   ([SetSelectionAfterSummaryScreen]); the census never pages the summary, so
   the walk goes on from the slot it opened. *)
let returning t ~box ~slot ~looks (l : look) =
  if l.summary = None && W.on_box_screen l.box then next_slot t ~box slot
  else if looks + 1 >= max_return_looks then
    (t, D.Fail "the box screen did not come back after the summary")
  else go t (Returning { box; slot; looks = looks + 1 }) Wait

(* B through "Continue BOX operations?" (NO), the storage menu and the PC list,
   until the overworld is seen twice. *)
let leaving t ~overworld_seen (l : look) =
  match l.box.view.screen with
  | Overworld when overworld_seen -> (t, D.Done)
  | Overworld -> go t (Leaving { overworld_seen = true }) Wait
  | Other -> (t, D.Wait)
  | _ -> go t (Leaving { overworld_seen = false }) B

let on_screen t (l : look) =
  match t.phase with
  | Walking (Opening { booted; boot_looks; message_seen }) ->
      walk t (W.opening ~booted ~boot_looks ~message_seen l.box)
  | Walking (Browsing { box; slot; blank_looks }) ->
      browsing t ~box ~slot ~blank_looks l
  | Walking (Turning { presses; box }) -> walk t (W.turning ~presses ~box l.box)
  | Choosing { at; menu_looks; waits } -> choosing t ~at ~menu_looks ~waits l
  | Reading { at; looks; last } -> reading t ~at ~looks ~last l
  | Returning { box; slot; looks } -> returning t ~box ~slot ~looks l
  | Leaving { overworld_seen } -> leaving t ~overworld_seen l

(* The summary reads as no PC screen: its phases count their own looks. *)
let next t (l : look) =
  match (t.phase, l.box.view.screen) with
  | (Reading _ | Returning _), _ -> on_screen t l
  | _, Other when t.others + 1 >= D.max_others ->
      ( t,
        D.Fail (Printf.sprintf "no PC screen settled in %d looks" D.max_others)
      )
  | _, Other -> ({ t with others = t.others + 1 }, D.Wait)
  | _ -> on_screen { t with others = 0 } l
