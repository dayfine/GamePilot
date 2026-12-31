module S = Frlg_readers.Pc_screen
module W = Pc_box_walk

type look = {
  view : S.view;
  label : string option;
  species : string option;
  box_full : bool;
  remove_mail : bool;
  hands : int list;
}

type press = W.press =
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

type target = { species : string; slot : int option }

let by_species species = { species; slot = None }
let in_slot ~slot species = { species; slot = Some slot }

type panel_phase =
  | Rewind  (** Move UP to slot 0 before scanning a new target. *)
  | Scan of int list
      (** Scanning DOWN from 0; matching slots, highest first. *)
  | Select of int list
      (** Stepping to the highest remaining match to press A. *)

type t = {
  targets : target list;  (** Still to store, the next first. *)
  stored : string list;  (** Newest first. *)
  boot : W.boot;
  others : int;
  storing : bool;  (** A on the chooser, the store not yet seen. *)
  box : Pc_box_choice.t;
  panel : panel_phase;
  saw_mail : bool;  (** A slot for the current target held Mail. *)
  last_hands : (int list * int) option;
      (** The last party panel look's lit hand areas and the cursor taken. *)
}

let pc_list_tops = W.pc_list_tops
let deposit_row = "DEPOSIT POKéMON"
let store_row = "STORE"
let max_others = 10
let boot_reads = W.boot_reads
let last_slot = 5

let start_targets ?(boxes = []) targets =
  {
    box = Pc_box_choice.start boxes;
    targets;
    stored = [];
    boot = W.boot_start;
    others = 0;
    storing = false;
    panel = Rewind;
    saw_mail = false;
    last_hands = None;
  }

let start species = start_targets (List.map by_species species)
let deposited t = List.rev t.stored
let finished t = t.targets = []

let settled t (v : S.view) =
  match v.screen with
  | Other -> false
  | Party_panel -> finished t || v.cursor <> None
  | _ -> true

let open_screen t (look : look) =
  if finished t && look.view.screen <> Text then
    (t, if look.view.screen = Overworld then Done else B)
  else
    let mismatch = Fail "the storage menu's row 2 did not read as DEPOSIT" in
    match
      W.open_storage ~row:1 ~label:deposit_row ~fail_before:"deposit" ~mismatch
        t.boot look.view look.label
    with
    | `Chosen -> (t, A)
    | `Step (boot, p) -> ({ t with boot }, p)
    | `Outside -> (t, Wait)

let holds_mail target =
  target
  ^ " holds Mail: the game will not store it (\"Please remove the MAIL.\")"

let drop_mail_match = function Select (_ :: rest) -> rest | _ -> []

(* The slot stored from, from 1: the match A was pressed on. *)
let stored_slot t =
  match t.panel with Select (m :: _) -> Some (m + 1) | _ -> None

(* A later target named by a slot after the one stored: moved up. *)
let shift_after stored (target : target) =
  match (stored, target.slot) with
  | Some s, Some n when n > s -> { target with slot = Some (n - 1) }
  | _ -> target

(* After a store, the targets left: the next dropped, the others' slots as
   the party now holds them. *)
let after_store t =
  match t.targets with
  | [] -> t
  | stored :: rest ->
      {
        t with
        storing = false;
        stored = stored.species :: t.stored;
        targets = List.map (shift_after (stored_slot t)) rest;
        panel = Rewind;
        saw_mail = false;
      }

(* A on the match only while PKMN DATA shows the target: a cursor read wrong
   would store another member. *)
let select_on t target matches species =
  match species with
  | Some s when s <> target ->
      (t, Fail (Printf.sprintf "the slot to store shows %s, not %s" s target))
  | _ -> ({ t with panel = Select matches }, A)

let select_match t target cursor species matches =
  match matches with
  | [] when t.saw_mail -> (t, Fail (holds_mail target))
  | [] -> (t, Fail ("no " ^ target ^ " in the party panel"))
  | m :: _ when cursor = m -> select_on t target matches species
  | m :: _ when cursor > m -> ({ t with panel = Select matches }, Up)
  | _ -> ({ t with panel = Select matches }, Down)

let add_match target cursor species matches =
  if species = Some target && not (List.mem cursor matches) then
    cursor :: matches
  else matches

let scan_slot t target cursor species matches =
  let matches = add_match target cursor species matches in
  if cursor = last_slot then select_match t target cursor species matches
  else ({ t with panel = Scan matches }, Down)

(* A target named by its slot: the cursor to it, and A once PKMN DATA there
   shows its species. *)
let slot_step t (target : target) slot cursor species =
  let index = slot - 1 in
  if cursor > index then (t, Up)
  else if cursor < index then (t, Down)
  else
    match species with
    | Some s when s = target.species -> ({ t with panel = Select [ index ] }, A)
    | Some s ->
        ( t,
          Fail (Printf.sprintf "slot %d shows %s, not %s" slot s target.species)
        )
    | None -> (t, Wait)

(* The last matching occupied slot without Mail: a new catch is appended to
   the party, so it is stored rather than an earlier one of its species. *)
let species_step t target cursor species =
  match t.panel with
  | Rewind when cursor > 0 -> (t, Up)
  | Rewind -> scan_slot t target cursor species []
  | Scan matches when cursor > last_slot ->
      select_match t target cursor species matches
  | Scan matches -> scan_slot t target cursor species matches
  | Select matches -> select_match t target cursor species matches

let panel_step t (target : target) cursor species =
  match (target.slot, t.panel) with
  | Some _, Select [] -> select_match t target.species cursor species []
  | Some slot, _ -> slot_step t target slot cursor species
  | None, _ -> species_step t target.species cursor species

(* The hand among the lit areas: the one alone; else the one newly lit since
   the last look (the others are white icons); else, none changed, the cursor
   taken then; else the reader's whitest, as the fork. The fork has only the
   whitest, which a white icon (Lugia) beats wherever the hand is. *)
let hand_cursor t (look : look) =
  match (look.hands, t.last_hands) with
  | [ h ], _ -> Some h
  | (_ :: _ :: _ as hands), Some (last, cursor) -> (
      match List.filter (fun h -> not (List.mem h last)) hands with
      | [ h ] -> Some h
      | [] when hands = last -> Some cursor
      | _ -> look.view.cursor)
  | _ -> look.view.cursor

let party_panel t (look : look) =
  let t = if t.storing then after_store t else t in
  let cursor = hand_cursor t look in
  let t =
    { t with last_hands = Option.map (fun c -> (look.hands, c)) cursor }
  in
  match (t.targets, cursor) with
  | _ :: _, _ when look.remove_mail ->
      ({ t with panel = Select (drop_mail_match t.panel); saw_mail = true }, B)
  | [], _ -> (t, B)
  | target :: _, Some cursor -> panel_step t target cursor look.species
  | target :: _, None ->
      (t, Fail ("no " ^ target.species ^ " in the party panel"))

(* A only on STORE: RELEASE, three rows below, is never reached. *)
let mon_menu t (look : look) =
  if finished t then (t, B)
  else if look.view.cursor = Some 0 && look.label = Some store_row then (t, A)
  else (t, Fail "the Pokemon's menu is not on STORE")

(* After "The BOX is full." ([Task_DepositMenu] waits for a key) B brings the
   question back, on the full box; seen again, that B was lost. *)
let box_chooser t (look : look) =
  if look.box_full && not t.storing then (t, B)
  else if look.box_full then
    match Pc_box_choice.full t.box with
    | Ok box -> ({ t with storing = false; box }, B)
    | Error why -> (t, Fail why)
  else if t.storing then (t, Wait)
  else
    match Pc_box_choice.turn t.box with
    | Some (box, Turn_right) -> ({ t with box }, Right)
    | Some (box, Turn_left) -> ({ t with box }, Left)
    | None -> ({ t with storing = true }, A)

let on_screen t (look : look) =
  match look.view.screen with
  | Overworld | Text | Pc_list | Storage_menu -> open_screen t look
  | Party_panel -> party_panel t look
  | Mon_menu -> mon_menu t look
  | Box_chooser -> box_chooser t look
  | Yes_no ->
      if finished t then (t, B) else (t, Fail "a YES/NO before the deposit")
  | Box_grid -> (t, Fail "the box grid opened for a deposit")
  | Other -> (t, Wait)

let next t (look : look) =
  if settled t look.view then
    let boot =
      if look.view.screen = Text then t.boot
      else { t.boot with message_seen = false }
    in
    let last_hands =
      if look.view.screen = Party_panel then t.last_hands else None
    in
    on_screen { t with others = 0; boot; last_hands } look
  else if t.others + 1 >= max_others then
    (t, Fail (Printf.sprintf "no PC screen settled in %d looks" max_others))
  else ({ t with others = t.others + 1 }, Wait)

let press_to_string = function
  | A -> "A"
  | B -> "B"
  | Up -> "UP"
  | Down -> "DOWN"
  | Left -> "LEFT"
  | Right -> "RIGHT"
  | Box_title -> "START"
  | Box_left -> "BOX LEFT"
  | Box_right -> "BOX RIGHT"
  | Wait -> "wait"
  | Done -> "done"
  | Fail why -> "fail: " ^ why
