open Frlg_readers
module M = Menu_input
module Text = Frlg_text

type trigger = {
  box3_title : string;
  partner_box : int;
  partner_slot : int option;
}

type game_steps = {
  open_move_pokemon : unit -> unit;
  press : Wire.button -> unit;
  read_title : string list -> string option;
  slot_empty : unit -> bool option;
  read_grid : unit -> bool list option;
  ace_at_hand : unit -> bool;
  hand_quick : unit -> bool option;
  await_alive : string -> bool;
  close : unit -> unit;
}

let boxes = 14
let slots = 30
let ace_box = 3
let alive_timeout_ms = 3000
let quoted s = "\"" ^ s ^ "\""

(* With the hand on the title: [toward] (LEFT or RIGHT, never L and R: the help
   system's) until it reads [name]. *)
let rec scroll_to steps ~toward name tries =
  match steps.read_title [ name ] with
  | Some _ -> ()
  | None when tries = 0 ->
      M.fail "ace_box_not_found" ("no box title reads " ^ quoted name)
  | None ->
      steps.press toward;
      scroll_to steps ~toward name (tries - 1)

let presses n b = List.init n (fun _ -> b)

(* The hand the shortest way (Box_hand) in box [box], slots from 1; in Box 3
   never over slot 1 (0x0351) on the way, only onto it. *)
let hand steps box ~from ~to_ =
  let avoid = if box = ace_box then [ 0 ] else [] in
  match Box_hand.path ~avoid ~from ~to_ () with
  | Ok moves -> List.iter steps.press moves
  | Error e -> M.fail "box_hand_no_path" (Printf.sprintf "Box %d: %s" box e)

let spot slot = Box_hand.Slot (slot - 1)
let title_to_slot steps box slot = hand steps box ~from:Title ~to_:(spot slot)
let slot_to_title steps box slot = hand steps box ~from:(spot slot) ~to_:Title

(* With the hand on the title: [count] boxes from Box 3 to [box], LEFT
   below it and RIGHT above it (pokemon_storage_system_tasks.c
   [INPUT_SCROLL_LEFT], [INPUT_SCROLL_RIGHT]: the box before or after); back
   from [box] to Box 3 with [~back]. Counted, not read: only Box 3's title
   is given, and a carried Pokémon covers the title's left. *)
let scroll_boxes steps ?(back = false) box =
  let ahead = box > ace_box <> back in
  List.iter steps.press
    (presses (abs (box - ace_box)) (if ahead then Wire.Right else Wire.Left))

(* SELECT toggles the quick (orange) hand: A picks a Pokémon up with no menu,
   and A over a slot shifts or places it ([ToggleCursorMultiMoveMode]). *)
let quick_on steps =
  if steps.hand_quick () <> Some true then (
    steps.press Wire.Select;
    if steps.hand_quick () <> Some true then
      M.fail "ace_hand_not_quick" "SELECT did not turn the hand orange")

let quick_off steps =
  steps.press Wire.Select;
  if steps.hand_quick () <> Some false then
    M.fail "ace_hand_not_quick" "SELECT did not turn the hand back"

let slot_to_slot steps box a b = hand steps box ~from:(spot a) ~to_:(spot b)

(* Box 3's first slots are 0x0351 and the empty slot 2. *)
let first_searched box = if box = ace_box then 3 else 1

(* With the hand on [box]'s title: the first slot from [first] in reading
   order that the box's grid, read from one frame, shows holding a Pokémon. *)
let first_occupied steps box first =
  let searched = List.init (slots - first + 1) (fun i -> first + i) in
  let held grid =
    List.find_opt (fun slot -> List.nth grid (slot - 1)) searched
  in
  match Option.map held (steps.read_grid ()) with
  | None ->
      M.fail "ace_partner_missing"
        (Printf.sprintf "Box %d's slots do not read" box)
  | Some (Some slot) -> slot
  | Some None ->
      M.fail "ace_partner_missing"
        (Printf.sprintf "Box %d holds no Pokémon" box)

(* With the hand on [box]'s title: to the partner's slot, the one given or
   else the box's first that holds a Pokémon, which PKMN DATA must show. *)
let find_partner steps t =
  let slot =
    match t.partner_slot with
    | Some slot -> slot
    | None -> first_occupied steps t.partner_box (first_searched t.partner_box)
  in
  title_to_slot steps t.partner_box slot;
  if steps.slot_empty () <> Some false then
    M.fail "ace_partner_missing"
      (Printf.sprintf "Box %d slot %d holds no Pokémon" t.partner_box slot);
  slot

(* The partner, any Pokémon in [partner_box] ({!find_partner}), to Box 3
   slot 2, carried in the quick hand (left on); the hand starts on Box 3
   slot 2, which is empty, and ends there. *)
let fetch_partner steps ~log t =
  slot_to_title steps ace_box 2;
  scroll_boxes steps t.partner_box;
  let slot = find_partner steps t in
  (* The quick hand reads only over the first slot. *)
  slot_to_slot steps t.partner_box slot 1;
  quick_on steps;
  slot_to_slot steps t.partner_box 1 slot;
  steps.press Wire.A;
  slot_to_title steps t.partner_box slot;
  scroll_boxes steps ~back:true t.partner_box;
  title_to_slot steps ace_box 2;
  steps.press Wire.A;
  steps.press Wire.Up;
  if steps.read_title [ t.box3_title ] = None then
    M.fail "ace_box_not_found"
      ("the partner was put down in a box not titled " ^ quoted t.box3_title);
  title_to_slot steps ace_box 2;
  if steps.slot_empty () <> Some false then
    M.fail "ace_partner_missing" "the partner did not land in Box 3 slot 2";
  log
    (Printf.sprintf "PC: the Pokémon in Box %d slot %d moved to Box 3 slot 2."
       t.partner_box slot)

(* Box 3 slot 2 holds the partner (any Pokémon), else it is fetched. *)
let place_partner steps ~log t =
  steps.press Wire.Up;
  scroll_to steps ~toward:Wire.Right t.box3_title boxes;
  title_to_slot steps ace_box 2;
  match steps.slot_empty () with
  | Some false -> log "PC: Box 3 slot 2 holds the partner."
  | Some true -> fetch_partner steps ~log t
  | None -> M.fail "ace_partner_missing" "Box 3 slot 2 does not read"

(* From Box 3 slot 2: 0x0351 shifted with the partner twice, the second
   picking it up again: its PKMN DATA name overruns [monPlaceChangeFunc]. *)
let swap_twice steps ~log =
  steps.press Wire.Left;
  if not (steps.ace_at_hand ()) then
    M.fail "ace_not_in_slot" "Box 3 slot 1 does not show species 0x0351";
  quick_on steps;
  steps.press Wire.A;
  steps.press Wire.Right;
  steps.press Wire.A;
  steps.press Wire.A;
  log "PC: 0x0351 shifted with the partner twice.";
  steps.press Wire.Left;
  steps.press Wire.A;
  quick_off steps

let run steps ~log t =
  steps.open_move_pokemon ();
  place_partner steps ~log t;
  swap_twice steps ~log;
  steps.press Wire.Up;
  if not (steps.await_alive t.box3_title) then
    M.fail "ace_game_stopped" "the box title does not read after the swaps";
  log "PC: the box screen still answers.";
  title_to_slot steps ace_box 1;
  if not (steps.ace_at_hand ()) then
    M.fail "ace_moved"
      "Box 3 slot 1 does not show species 0x0351 after the code";
  (* 0x0351's name covers the PKMN DATA strip that tells the box screen
     ({!Pc_screen}): left from its slot, "Continue BOX operations?" reads as the
     overworld. *)
  slot_to_title steps ace_box 1;
  steps.close ()

(* Measured on mGBA: a box scroll takes about 50 frames, a shift 40. *)
let hold_ms = 100
let hand_ms = 500
let scroll_ms = 1200
let shift_ms = 1200
let look_timeout_ms = 1000

let press_wait ms b =
  ignore (Effects.submit [ M.hold ~hold_ms ~cooldown_ms:ms b ])

let press b =
  match b with
  | Wire.Right | Wire.Left -> press_wait scroll_ms b
  | Wire.A -> press_wait shift_ms b
  | _ -> press_wait hand_ms b

let reading probes f =
  Effects.with_probes probes (fun () ->
      match Effects.await ~timeout_ms:look_timeout_ms (fun _ -> true) with
      | Holds m -> f m
      | Timeout -> None)

let box_reading f = reading Pc_box_screen.probes f
let read_grid () = reading Pc_box_occupancy.probes Pc_box_occupancy.occupied

let read_title candidates =
  match Text.Box_title.read (Text_data.glyphs ()) candidates with
  | Ok (Read { text; _ }) -> Some text
  | Ok (No_match _) | Error _ -> None

(* 0x0351 as frlg.ace_setup leaves it: Ace_mail's check of Box 3 slot 1. *)
let ace_level = 100

let ace_slot : Ace_mail.slot_check =
  {
    box = ace_box;
    slot = 1;
    occupied = true;
    level = Some ace_level;
    male = Some true;
  }

let ace_at_hand () =
  box_reading (fun m ->
      Some (Ace_mail.slot_verdict ace_slot (Ace_mail.box_view m)))
  = Some Ace_mail.As_asked

let alive_reads = alive_timeout_ms / look_timeout_ms

let rec await_alive_after tries name =
  read_title [ name ] = Some name
  || (tries > 0 && await_alive_after (tries - 1) name)

let open_move_pokemon ~log () =
  Effects.with_probes Pc_screen.probes (fun () ->
      Pc_box.to_box_screen ~log Pc_box.screen_game_steps)

let close ~log () =
  Effects.with_probes Pc_screen.probes (fun () ->
      Pc_box.leave ~log Pc_box.screen_game_steps)

let slot_empty () =
  box_reading (fun m -> Option.map not (Pc_box_screen.panel_occupied m))

let screen_game_steps ~log =
  {
    open_move_pokemon = open_move_pokemon ~log;
    press;
    read_title;
    slot_empty;
    read_grid;
    ace_at_hand;
    hand_quick = (fun () -> box_reading Pc_box_screen.hand_quick);
    await_alive = await_alive_after alive_reads;
    close = close ~log;
  }

let ( let* ) = Json_field.( let* )

let in_range ~where ~most name n =
  if n < 1 || n > most then
    Json_field.error "%s%s is %d, not 1-%d" where name n most
  else Ok n

let int_opt ~where ~most name args =
  if Json_field.has name args then
    let* n = Json_field.int ~where name args in
    Result.map Option.some (in_range ~where ~most name n)
  else Ok None

(* Box 3's name: the arg if given, else the run's item's ({!Ace_presets}). *)
let box3_title ~where ~options args =
  if Json_field.has "box3_title" args then
    Json_field.string ~where "box3_title" args
  else
    match Ace_presets.run_item options with
    | Ok (_, item) -> Ok (Ace_presets.box_name item ace_box)
    | Error e -> Json_field.error "%sno box3_title, and %s" where e

(* The fields are read last first, the order in which the decoder that raised
   read them, so args with two bad fields report the same one. *)
let decode ~options ~where args =
  let* partner_slot = int_opt ~where ~most:slots "partner_slot" args in
  let* partner_box = int_opt ~where ~most:boxes "partner_box" args in
  let partner_box = Option.value ~default:1 partner_box in
  let* box3_title = box3_title ~where ~options args in
  if partner_box = ace_box && partner_slot = Some 1 then
    Json_field.error "%sBox 3 slot 1 is 0x0351, not a partner" where
  else Ok { box3_title; partner_box; partner_slot }

let ace_trigger ~log ~options (_ : Pokemon_engine.Plan.event) args =
  Result.bind
    (Action_args.decode ~action:"ace_trigger" (decode ~options) args)
    (fun t -> M.run (fun () -> run (screen_game_steps ~log) ~log t))

let handlers ~log ~options = [ ("ace_trigger", ace_trigger ~log ~options) ]
