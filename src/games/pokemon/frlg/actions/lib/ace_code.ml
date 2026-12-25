module M = Menu_input
module P = Ace_presets
module W = Frlg_readers.Pc_box_screen

type wallpaper_read = Title_wallpaper.t =
  | No_box_screen
  | Shows of W.wallpaper option
  | Stars

type game_steps = {
  open_move_pokemon : unit -> unit;
  press : Wire.button -> unit;
  read_title : string list -> string option;
  read_wallpaper : unit -> wallpaper_read;
  read_grid : unit -> bool list option;
  ace_at_hand : unit -> bool;
  name_title : others:string list -> string -> unit;
  close : unit -> unit;
}

let box_numbers = List.init P.boxes (fun i -> i + 1)

let from_slot first =
  List.init (Ace_trigger.slots - first + 1) (fun i -> first + i)

(* pomeg's FRLG FAQ: Box 13 from slot 7, and Box 14. *)
let names_box = 13
let first_named_slot = 7

let empty_slots =
  [ (names_box, from_slot first_named_slot); (names_box + 1, from_slot 1) ]

let quoted s = "\"" ^ s ^ "\""

let all_names t =
  List.sort_uniq compare (List.concat_map (P.known_names t) box_numbers)

(* The title as box [b]'s: [None] when it reads no name; fails when it reads
   only another box's. *)
let title_of steps t b =
  match steps.read_title (all_names t) with
  | Some name when not (List.mem name (P.known_names t b)) ->
      M.fail "ace_box_lost"
        (Printf.sprintf "Box %d's title reads %s, another box's name" b
           (quoted name))
  | read -> read

let rec to_box1 steps t tries =
  match steps.read_title (all_names t) with
  | Some name when List.mem name (P.known_names t 1) -> ()
  | _ when tries = 0 -> M.fail "ace_box_lost" "no box title reads as Box 1"
  | _ ->
      steps.press Wire.Right;
      to_box1 steps t (tries - 1)

let wallpaper_shown = function
  | Some w -> "the " ^ W.wallpaper_name w ^ " wallpaper"
  | None -> "none of the new game's wallpapers (Forest, City, Desert, Savanna)"

(* The bar read, once more when no box screen showed (no frame in time, or a
   frame between two screens). *)
let read_wallpaper steps =
  match steps.read_wallpaper () with
  | No_box_screen -> steps.read_wallpaper ()
  | (Shows _ | Stars) as read -> read

let wrong_wallpaper b shown =
  let want = W.wallpaper_name (W.default_wallpaper b) in
  M.fail "ace_box_wallpaper"
    (Printf.sprintf
       "Box %d shows %s, not its default %s: set it back to %s (WALLPAPER on \
        the box title's menu) before the code is entered"
       b (wallpaper_shown shown) want want)

let no_box_screen b =
  M.fail "ace_box_unread"
    (Printf.sprintf
       "Box %d's wallpaper was not read: the box screen did not show, twice" b)

(* Box [b] must show its new game's wallpaper (or Stars on Box 1): one the
   player changed fails, since the boxes are counted by it. *)
let check_wallpaper b = function
  | No_box_screen -> no_box_screen b
  | Stars when b = 1 -> ()
  | Stars -> wrong_wallpaper b None
  | Shows shown when shown <> Some (W.default_wallpaper b) ->
      wrong_wallpaper b shown
  | Shows _ -> ()

(* With the hand on the title: the box screen opened, the title shown, Box 1
   found, by its name and its wallpaper. *)
let open_at_box1 steps t =
  steps.open_move_pokemon ();
  steps.press Wire.Up;
  to_box1 steps t P.boxes;
  check_wallpaper 1 (read_wallpaper steps)

let before b = if b = 1 then P.boxes else b - 1

(* A title that reads as box [b - 1]'s and not [b]'s: the scroll was lost. *)
let still_before t b name =
  List.mem name (P.known_names t (before b))
  && not (List.mem name (P.known_names t b))

(* A title that reads as box [b]'s and not [b - 1]'s. *)
let reached t b name =
  List.mem name (P.known_names t b)
  && not (List.mem name (P.known_names t (before b)))

(* After RIGHT toward box [b]: still on the box before, by its title, or by
   its wallpaper when the title does not tell them apart (Boxes 12 to 14 are
   all [A]; consecutive boxes' defaults always differ, and Box 1 may show
   Stars). *)
let dropped t b title shown =
  match title with
  | Some name when still_before t b name -> true
  | Some name when reached t b name -> false
  | _ ->
      shown = Shows (Some (W.default_wallpaper (before b)))
      || (before b = 1 && shown = Stars)

let scroll_tries = 3

(* With the hand on box [b - 1]'s title: RIGHT to box [b]'s, pressed again
   while the title or the wallpaper still shows the box before (a RIGHT the
   screen dropped on mGBA, right after a rename); box [b]'s wallpaper must
   then show. *)
let rec next_box steps t b tries =
  steps.press Wire.Right;
  let title = steps.read_title (all_names t) in
  let shown = read_wallpaper steps in
  if dropped t b title shown then (
    if tries = 0 then
      M.fail "ace_box_lost" (Printf.sprintf "RIGHT did not reach Box %d" b);
    next_box steps t b (tries - 1))
  else check_wallpaper b shown

(* From box [from]'s title RIGHT to box [to_]'s, which must read. *)
let scroll steps t ~from to_ =
  List.iter
    (fun b -> next_box steps t b scroll_tries)
    (List.init (to_ - from) (fun i -> from + i + 1));
  if title_of steps t to_ = None then
    M.fail "ace_box_lost" (Printf.sprintf "Box %d's title does not read" to_)

(* On Box 14's title: RIGHT wraps to Box 1, whose title must read [box1]
   (any of its names when [None]): the count of boxes held, though Boxes 12
   to 14 share a name. *)
let wrap_to_box1 steps t box1 =
  next_box steps t 1 scroll_tries;
  let ok =
    match (steps.read_title (all_names t), box1) with
    | Some name, Some want -> name = want
    | Some name, None -> List.mem name (P.known_names t 1)
    | None, _ -> false
  in
  if not ok then
    M.fail "ace_box_lost" "RIGHT from what was counted as Box 14 is not Box 1"

let ace_box = 3

(* The hand the shortest way (Box_hand) in box [b], slots from 1; in Box 3
   never over slot 1 (0x0351) on the way. *)
let hand steps b ~from ~to_ =
  let avoid = if b = ace_box then [ 0 ] else [] in
  match Box_hand.path ~avoid ~from ~to_ () with
  | Ok presses -> List.iter steps.press presses
  | Error e -> M.fail "box_hand_no_path" (Printf.sprintf "Box %d: %s" b e)

let slot s = Box_hand.Slot (s - 1)
let from_title steps b s = hand steps b ~from:Box_hand.Title ~to_:(slot s)
let to_title steps b s = hand steps b ~from:(slot s) ~to_:Box_hand.Title

(* The first of [slots] (from 1) that [grid] shows holding a Pokémon. *)
let first_held grid slots = List.find_opt (fun s -> List.nth grid (s - 1)) slots
let last slots = List.nth slots (List.length slots - 1)

(* With the hand on box [b]'s title: its grid read from one frame, every one
   of [slots] empty. *)
let check_empty steps ~log b slots =
  match Option.map (fun grid -> first_held grid slots) (steps.read_grid ()) with
  | None ->
      M.fail "ace_box_not_empty" (Printf.sprintf "Box %d's slots do not read" b)
  | Some (Some s) ->
      M.fail "ace_box_not_empty"
        (Printf.sprintf "Box %d slot %d holds a Pokémon" b s)
  | Some None ->
      log
        (Printf.sprintf "PC: Box %d slots %d-%d empty." b (List.hd slots)
           (last slots))

(* The trigger swaps 0x0351 with it: missing, the code would not run. *)
let check_partner steps ~log =
  if Option.map (fun g -> List.nth g 1) (steps.read_grid ()) <> Some true then
    M.fail "ace_partner_missing" "Box 3 slot 2 shows no partner";
  log "PC: Box 3 slot 2 holds the partner."

(* 0x0351 read on PKMN DATA with the hand on it, not on the grid, which reads
   an invalid species' grey question mark as empty. *)
let check_ace steps ~log t =
  scroll steps t ~from:1 ace_box;
  check_partner steps ~log;
  from_title steps ace_box 1;
  if not (steps.ace_at_hand ()) then
    M.fail "ace_not_in_slot" "Box 3 slot 1 does not show species 0x0351";
  log "PC: Box 3 slot 1 shows 0x0351.";
  to_title steps ace_box 1

(* From Box 1's title round to it again: 0x0351 first, since the hand on it
   can leave a Bad EGG in Box 13, then the slots the code runs through. *)
let check_ace_and_slots steps ~log t =
  check_ace steps ~log t;
  ignore
    (List.fold_left
       (fun at (b, slots) ->
         scroll steps t ~from:at b;
         check_empty steps ~log b slots;
         b)
       ace_box empty_slots);
  wrap_to_box1 steps t None

let check_boxes steps ~log t =
  open_at_box1 steps t;
  check_ace_and_slots steps ~log t;
  steps.close ()

let name_box steps ~log t item b =
  let want = P.box_name item b in
  match title_of steps t b with
  | Some name when name = want ->
      log (Printf.sprintf "PC: Box %d is %s already." b (quoted want))
  | Some name -> steps.name_title ~others:[ name ] want
  | None ->
      log (Printf.sprintf "PC: Box %d's title reads no known name." b);
      steps.name_title ~others:[] want

(* From the overworld, [f] on each box's title in turn, Box 1's name read
   again after the wrap. The hand ends on Box 1's title. *)
let each_box steps t item f =
  open_at_box1 steps t;
  List.iter
    (fun b ->
      if b > 1 then next_box steps t b scroll_tries;
      f b)
    box_numbers;
  wrap_to_box1 steps t (Some (P.box_name item 1))

let enter_code steps ~log t item =
  each_box steps t item (name_box steps ~log t item);
  steps.close ()

let check_title steps t item b =
  let read =
    Option.fold ~none:"no known name" ~some:quoted (title_of steps t b)
  in
  let want = quoted (P.box_name item b) in
  if read <> want then
    M.fail "ace_code_wrong"
      (Printf.sprintf "Box %d's title reads %s, not %s" b read want)

let check_code steps ~log t item =
  each_box steps t item (check_title steps t item);
  log (Printf.sprintf "PC: all %d box names read as the code." P.boxes);
  check_ace_and_slots steps ~log t;
  steps.close ()

let screen_game_steps ~log =
  let box = Ace_trigger.screen_game_steps ~log in
  let rename = Box_rename.screen_game_steps ~log in
  {
    open_move_pokemon = box.open_move_pokemon;
    press = box.press;
    read_title = box.read_title;
    read_wallpaper = Title_wallpaper.read;
    read_grid = box.read_grid;
    ace_at_hand = box.ace_at_hand;
    name_title = Box_rename.name_on_title rename ~log;
    close = box.close;
  }

let bad_args e = Error (Pokemon_engine.Failure.cause ~repeats:true "bad_args" e)

let with_item ~options f (_ : Pokemon_engine.Plan.event) (_ : Json_field.obj) =
  match P.run_item options with
  | Error e -> bad_args e
  | Ok (t, item) -> M.run (fun () -> f t item)

let handlers ~log ~options =
  let action name f =
    (name, with_item ~options (f (screen_game_steps ~log) ~log))
  in
  [
    action "ace_check_boxes" (fun steps ~log t _ -> check_boxes steps ~log t);
    action "ace_enter_code" enter_code;
    action "ace_check_code" check_code;
  ]
