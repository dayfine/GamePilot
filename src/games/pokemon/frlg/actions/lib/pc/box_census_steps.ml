(* The opening is Pc_box_walk's. Each box's grid is read once it reads twice
   alike: on the first box with the hand on its first slot, on the others with
   the hand on the title after RIGHT, where it spoils no slot. A grid that
   never settles has every slot visited. Fails as Pc_deposit_steps on a screen
   that does not settle, or when a Pokémon's menu does not show, read or reach
   SUMMARY. *)

module W = Pc_box_walk
module D = Pc_deposit_steps
module R = Box_census_route
module Budget = Box_census_budget
module Menu = Box_census_menu

type summary = { species : string option; level : int option; shiny : bool }
type menu = Menu.t = { row : int; label : string option }

type look = {
  box : W.look;
  grid : bool list option;
  menu : menu option;
  summary : summary option;
}

type entry = {
  box : int;
  walked : int;
  slot : int;
  position : int;
  species : string option;
  level : int option;
  shiny : bool option;
}

(* The slot whose summary is being opened, what PKMN DATA named there, and the
   slots of its box still to visit after it. *)
type at = { box : int; position : int; panel : string option; rest : int list }

type phase =
  | Opening of W.walk
  | Surveying of {
      box : int;
      hand : R.hand;
      last : bool list option;
      looks : int;
    }
  | Visiting of {
      box : int;
      hand : R.hand;
      targets : int list;
      blank_looks : int;
    }
  | Turning of { presses : D.press list; box : int }
  | Choosing of { at : at; menu_looks : int; waits : int }
  | Reading of { at : at; looks : int; last : string option }
  | Returning of { at : at; looks : int }
  | Leaving of { overworld_seen : bool }

type t = {
  phase : phase;
  others : int;
  off_box : int;  (** Looks in a row at a PC screen that is no box screen. *)
  check : string -> bool;
  summaries : int;  (** Summaries opened so far. *)
  entries : entry list;  (** Newest first. *)
}

let total_boxes = W.total_boxes
let max_looks t = Budget.max_looks ~summaries:t.summaries

let start ~check =
  {
    phase = Opening W.start;
    others = 0;
    off_box = 0;
    check;
    summaries = 0;
    entries = [];
  }

let entries t = List.rev t.entries

let box t =
  match t.phase with
  | Surveying { box; last = Some _; _ } | Visiting { box; _ } -> Some box
  | Choosing { at; _ } | Reading { at; _ } | Returning { at; _ } -> Some at.box
  | Opening _ | Surveying { last = None; _ } | Turning _ | Leaving _ -> None

let surveying t = match t.phase with Surveying _ -> true | _ -> false
let go t phase (press : D.press) = ({ t with phase }, press)
let record t entry = { t with entries = entry :: t.entries }

let entry ?level ~box ~position ~species ~shiny () =
  {
    box;
    walked = box;
    slot = R.walk_index position;
    position;
    species;
    level;
    shiny;
  }

(* The presses on the box title to the next box: START first from a slot
   ([HandleInput_InBox_Normal]), then RIGHT ([HandleInput_BoxTitle]; the title
   wraps from the 14th box to the first, pokefirered [TOTAL_BOXES_COUNT]). *)
let turn t ~hand ~box =
  match hand with
  | R.Title -> go t (Turning { presses = []; box }) Box_right
  | R.Slot _ -> go t (Turning { presses = [ D.Box_right ]; box }) Box_title

(* Toward the next slot to visit, or out of the box: to the next box, or after
   the last one off the title (DOWN) and out with B. *)
let next_target t ~box ~hand targets =
  match targets with
  | target :: _ ->
      let p, hand = R.step hand target in
      go t (Visiting { box; hand; targets; blank_looks = 0 }) p
  | [] when box + 1 < total_boxes -> turn t ~hand ~box:(box + 1)
  | [] ->
      go t
        (Leaving { overworld_seen = false })
        (if hand = R.Title then Down else B)

let open_summary t at =
  go
    { t with summaries = t.summaries + 1 }
    (Choosing { at; menu_looks = 0; waits = 0 })
    A

let after_slot t ~box ~position rest =
  next_target t ~box ~hand:(R.Slot position) rest

let shows t ~box ~position ~rest species =
  if t.check species then
    open_summary t { box; position; panel = Some species; rest }
  else
    after_slot
      (record t (entry ~box ~position ~species:(Some species) ~shiny:None ()))
      ~box ~position rest

(* Passed: an occupied slot PKMN DATA named no species for gets its summary
   when the box screen read as such (an egg). One whose panel turns the screen
   into no box screen at all (a glitch Pokémon's "?" and garbled name) is kept
   unread and not opened: its summary is no safe place. An empty one (the grid
   saw the hand there, or misread) is passed by. *)
let passed t ~box ~position ~rest (l : W.look) =
  match (l.panel_empty, l.view.screen) with
  | Some false, Box_grid ->
      open_summary t { box; position; panel = l.species; rest }
  | Some false, _ ->
      after_slot
        (record t (entry ~box ~position ~species:None ~shiny:None ()))
        ~box ~position rest
  | _ -> after_slot t ~box ~position rest

(* The hand on the slot to visit: what PKMN DATA shows there, as the walk
   reads it. *)
let look_again t ~box ~position ~targets ~blank_looks =
  let hand = R.Slot position in
  go t (Visiting { box; hand; targets; blank_looks = blank_looks + 1 }) Wait

let on_target t ~box ~position ~targets ~rest ~blank_looks (l : look) =
  let slot = R.walk_index position in
  match W.read_slot ~box ~slot ~blank_looks l.box with
  | Off_screen -> (t, D.Wait)
  | Shows { species; _ } -> shows t ~box ~position ~rest species
  | Look_again _ -> look_again t ~box ~position ~targets ~blank_looks
  | Passed -> passed t ~box ~position ~rest l.box

(* On the slot to visit, read it; anywhere else, one press nearer. *)
let visiting t ~box ~hand ~targets ~blank_looks (l : look) =
  match (hand, targets) with
  | R.Slot position, target :: rest when position = target ->
      on_target t ~box ~position ~targets ~rest ~blank_looks l
  | _ when not (W.on_box_screen l.box) -> (t, D.Wait)
  | _ -> next_target t ~box ~hand targets

(* The box's grid read twice alike, then its slots to visit from this very
   look; every slot when it never settles. *)
let surveying_box t ~box ~hand ~last ~looks (l : look) =
  let visit grid =
    let targets = R.targets ~grid ~hand in
    visiting t ~box ~hand ~targets ~blank_looks:0 l
  in
  match l.grid with
  | _ when not (W.on_box_screen l.box) -> (t, D.Wait)
  | Some g when last = Some g -> visit (Some g)
  | _ when looks + 1 >= Budget.max_survey_looks -> visit None
  | grid -> go t (Surveying { box; hand; last = grid; looks = looks + 1 }) Wait

let surveying_from box hand = Surveying { box; hand; last = None; looks = 0 }

(* Through MOVE POKéMON, which opens with a full party too (WITHDRAW POKéMON
   answers "Can't take any more POKéMON."): its box screen opens with the hand
   on the first slot. *)
let opening t w (l : look) =
  match w with
  | W.Opening { booted; boot_looks; message_seen } -> (
      match W.opening ~into:W.move ~booted ~boot_looks ~message_seen l.box with
      | Browsing { box; _ }, p -> go t (surveying_from box (R.Slot 0)) p
      | w, p -> go t (Opening w) p)
  | W.Browsing _ | W.Turning _ -> (t, D.Fail "the census walks no box slot")

(* Each press of a box change waits for the box screen, as the walk does. *)
let turning t ~presses ~box (l : look) =
  match presses with
  | _ when not (W.on_box_screen l.box) -> (t, D.Wait)
  | [] -> surveying_box t ~box ~hand:R.Title ~last:None ~looks:0 l
  | p :: rest -> go t (Turning { presses = rest; box }) p

(* DOWN to SUMMARY in the Pokémon's menu, and A there. *)
let choosing t ~at ~menu_looks ~waits (l : look) =
  match Menu.answer ~menu_looks ~waits l.menu l.box.view.screen with
  | Open_summary -> go t (Reading { at; looks = 0; last = None }) A
  | Press_down -> (t, D.Down)
  | Unread -> go t (Choosing { at; menu_looks = menu_looks + 1; waits }) Wait
  | Not_shown -> go t (Choosing { at; menu_looks; waits = waits + 1 }) Wait
  | Refused why -> (t, D.Fail why)

(* The summary's info page, read twice alike (or the last read once the looks
   run out): the entry, then B back to the box. *)
let reading t ~(at : at) ~looks ~last (l : look) =
  let done_ ?level species shiny =
    let species = if species = None then at.panel else species in
    go
      (record t
         (entry ?level ~box:at.box ~position:at.position ~species ~shiny ()))
      (Returning { at; looks = 0 })
      B
  in
  match l.summary with
  | Some s when s.species <> None && s.species = last ->
      done_ ?level:s.level s.species (Some s.shiny)
  | Some s when looks + 1 >= Budget.max_summary_looks ->
      done_ ?level:s.level s.species (Some s.shiny)
  | Some s -> go t (Reading { at; looks = looks + 1; last = s.species }) Wait
  | None when looks + 1 >= Budget.max_summary_looks -> done_ None None
  | None -> go t (Reading { at; looks = looks + 1; last }) Wait

(* B puts the hand back on the slot last viewed
   ([SetSelectionAfterSummaryScreen]); the census never pages the summary, so
   the visit goes on from the slot it opened. *)
let returning t ~(at : at) ~looks (l : look) =
  if l.summary = None && W.on_box_screen l.box then
    after_slot t ~box:at.box ~position:at.position at.rest
  else if looks + 1 >= Budget.max_return_looks then
    (t, D.Fail "the box screen did not come back after the summary")
  else go t (Returning { at; looks = looks + 1 }) Wait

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
  | Opening w -> opening t w l
  | Surveying { box; hand; last; looks } ->
      surveying_box t ~box ~hand ~last ~looks l
  | Visiting { box; hand; targets; blank_looks } ->
      visiting t ~box ~hand ~targets ~blank_looks l
  | Turning { presses; box } -> turning t ~presses ~box l
  | Choosing { at; menu_looks; waits } -> choosing t ~at ~menu_looks ~waits l
  | Reading { at; looks; last } -> reading t ~at ~looks ~last l
  | Returning { at; looks } -> returning t ~at ~looks l
  | Leaving { overworld_seen } -> leaving t ~overworld_seen l

let on_boxes t =
  match t.phase with
  | Surveying _ | Visiting _ | Turning _ -> true
  | Opening _ | Choosing _ | Reading _ | Returning _ | Leaving _ -> false

(* The storage menu or a message where a box screen should be: the box screen
   never opened, or closed under the walk, and no press of the walk's fits. *)
let off_box t screen =
  if t.off_box + 1 >= Budget.max_off_box_looks then
    ( t,
      D.Fail
        (Printf.sprintf "the box screen did not show in %d looks: %s"
           Budget.max_off_box_looks
           (Frlg_readers.Pc_screen.screen_name screen)) )
  else ({ t with off_box = t.off_box + 1 }, D.Wait)

(* The summary reads as no PC screen: its phases count their own looks. *)
let next t (l : look) =
  match (t.phase, l.box.view.screen) with
  | (Reading _ | Returning _), _ -> on_screen t l
  | _, Other when t.others + 1 >= D.max_others ->
      ( t,
        D.Fail (Printf.sprintf "no PC screen settled in %d looks" D.max_others)
      )
  | _, Other -> ({ t with others = t.others + 1 }, D.Wait)
  | _, screen when on_boxes t && not (W.on_box_screen l.box) ->
      off_box { t with others = 0 } screen
  | _ -> on_screen { t with others = 0; off_box = 0 } l
