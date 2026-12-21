module S = Frlg_readers.Pc_screen

type look = {
  view : S.view;
  label : string option;
  species : string option;
  box_full : bool;
  remove_mail : bool;
  hands : int list;
}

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
  booted : bool;
  boot_looks : int;
  others : int;
  storing : bool;  (** A on the chooser, the store not yet seen. *)
  rights : int;  (** RIGHTs to press once the chooser's question is back. *)
  boxes : int;
  box : int option;  (** Every member to this box, else the first with room. *)
  message_seen : bool;  (** The last settled look read a message: B now. *)
  panel : panel_phase;
  saw_mail : bool;  (** A slot for the current target held Mail. *)
  last_hands : (int list * int) option;
      (** The last party panel look's lit hand areas and the cursor taken. *)
}

let pc_list_tops = [ "SOMEONE'S PC"; "BILL'S PC" ]
let deposit_row = "DEPOSIT POKéMON"
let store_row = "STORE"
let max_others = 10
let boot_reads = 4
let box_count = 14
let last_slot = 5

let start_targets ?box targets =
  {
    box;
    targets;
    stored = [];
    booted = false;
    boot_looks = 0;
    others = 0;
    storing = false;
    rights = Option.fold ~none:0 ~some:pred box;
    boxes = 0;
    message_seen = false;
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

let overworld t =
  if finished t then (t, Done)
  else if not t.booted then ({ t with booted = true }, A)
  else if t.boot_looks + 1 < boot_reads then
    ({ t with boot_looks = t.boot_looks + 1 }, Wait)
  else (t, Fail "the overworld came back before the deposit")

let label_is l (look : look) = look.label = Some l

let pc_list t (look : look) =
  match look.view.cursor with
  | _ when finished t -> (t, B)
  | Some c when c > 0 -> (t, Up)
  | _ when List.exists (fun l -> label_is l look) pc_list_tops -> (t, A)
  | _ -> (t, Fail "the PC list's top row did not read as a storage PC")

(* DEPOSIT is row 1; the menu wraps: the shorter way round. *)
let storage_menu t (look : look) =
  match look.view.cursor with
  | _ when finished t -> (t, B)
  | None -> (t, Fail "the storage menu's cursor did not read")
  | Some 1 when label_is deposit_row look -> (t, A)
  | Some 1 -> (t, Fail "the storage menu's row 2 did not read as DEPOSIT")
  | Some c -> (t, if c = 0 then Down else Up)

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
  else if look.view.cursor = Some 0 && label_is store_row look then (t, A)
  else (t, Fail "the Pokemon's menu is not on STORE")

(* The chooser opens on Box 1 in a new PC session (pokefirered
   InitStartingPosData), then on the box last stored in: a named box is
   [box - 1] RIGHTs away, and full fails. Else the first box with room: RIGHT
   after "The BOX is full." ([Task_DepositMenu] waits for a key); the fork
   names a box. *)
let box_chooser t (look : look) =
  match (look.box_full, t.box) with
  | true, Some box -> (t, Fail (Printf.sprintf "Box %d is full" box))
  | true, None -> ({ t with storing = false; rights = 1 }, B)
  | false, _ when t.storing -> (t, Wait)
  | false, _ when t.rights = 0 -> ({ t with storing = true }, A)
  | false, _ when t.boxes + 1 >= box_count -> (t, Fail "every box is full")
  | false, _ -> ({ t with rights = t.rights - 1; boxes = t.boxes + 1 }, Right)

(* B on a message only at the second look in a row: one still printing can
   have a menu right behind it ("Which PC should be accessed?", pokefirered
   pc.inc: message, waitmessage, then the list), and a B that lands as the
   list opens cancels it and turns the PC off. The fork presses B on any
   message. *)
let on_message t =
  let t = { t with boot_looks = boot_reads } in
  if t.message_seen then ({ t with message_seen = false }, B)
  else ({ t with message_seen = true }, Wait)

let on_screen t (look : look) =
  match look.view.screen with
  | Overworld -> overworld t
  | Text -> on_message t
  | Pc_list -> pc_list t look
  | Storage_menu -> storage_menu t look
  | Party_panel -> party_panel t look
  | Mon_menu -> mon_menu t look
  | Box_chooser -> box_chooser t look
  | Yes_no when finished t -> (t, B)
  | Yes_no -> (t, Fail "a YES/NO before the deposit")
  | Box_grid -> (t, Fail "the box grid opened for a deposit")
  | Other -> (t, Wait)

let next t (look : look) =
  if settled t look.view then
    let message_seen = t.message_seen && look.view.screen = Text in
    let last_hands =
      if look.view.screen = Party_panel then t.last_hands else None
    in
    on_screen { t with others = 0; message_seen; last_hands } look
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
