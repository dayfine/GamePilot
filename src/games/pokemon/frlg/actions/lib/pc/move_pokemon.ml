open Frlg_readers
module M = Menu_input
module P = Living_dex_plan
module Text = Frlg_text

type game_steps = {
  open_move_pokemon : unit -> unit;
  press : Wire.button -> unit;
  is_stars : unit -> bool;
  title_box : unit -> int option;
  wait_again : unit -> unit;
  read_species : unit -> string option;
  read_menu_row0 : unit -> string option;
  close : unit -> unit;
}

let ( let* ) = Result.bind
let fail code detail = Error (Pokemon_engine.Failure.cause code detail)
let total_boxes = Pc_box_walk.total_boxes
let ace_box = 3
let menu_reads = 3
let species_reads = 2

let repeat_press steps n btn =
  for _ = 1 to max 0 n do
    steps.press btn
  done

(* RIGHT on the title until [shows], at most [tries] presses. *)
let rec turn_until steps ~shows tries =
  shows ()
  || tries > 0
     &&
     (steps.press Wire.Right;
      turn_until steps ~shows (tries - 1))

let find_box1 steps tries =
  if turn_until steps ~shows:steps.is_stars tries then Ok ()
  else fail "box_one_unread" "no box title showed the Stars wallpaper (Box 1)"

(* The player has to change a wallpaper: these repeat, so no retry. *)
let box1_error detail =
  Error (Pokemon_engine.Failure.cause ~repeats:true "box_one_unread" detail)

(* Whether the box shown is Box 1. A new game's name decides alone; Stars
   counts only under a name of the player's own. A picture that comes late reads
   as no name, so such a title is looked at twice. *)
let shows_box1 steps =
  let title () = (steps.title_box (), steps.is_stars ()) in
  let mark =
    match title () with
    | (Some _, _) as named -> named
    | None, stars ->
        steps.wait_again ();
        let name, again = title () in
        (name, stars || again)
  in
  match mark with Some box, _ -> box = 1 | None, stars -> stars

(* Every box that may be Box 1, as RIGHTs from the one shown; 14 of them show it
   again. *)
let box1_candidates steps =
  let look turns =
    let found = shows_box1 steps in
    steps.press Wire.Right;
    if found then Some turns else None
  in
  List.filter_map Fun.id (List.init total_boxes look)

let no_box1 =
  "no box reads BOX1, or shows the Stars wallpaper under a name of its own: \
   set Box 1's wallpaper to Stars (WALLPAPER on the box title's menu), save, \
   and run again"

let many_box1 n =
  Printf.sprintf
    "%d boxes could be Box 1 (named BOX1, or the Stars wallpaper under a name \
     of its own): give the others another wallpaper, save, and run again"
    n

let find_named_box1 steps =
  match box1_candidates steps with
  | [ turns ] -> Ok turns
  | [] -> box1_error no_box1
  | many -> box1_error (many_box1 (List.length many))

let scroll_title steps ~from ~to_ =
  let cw = (to_ - from + total_boxes) mod total_boxes in
  let ccw = (from - to_ + total_boxes) mod total_boxes in
  if cw <= ccw then repeat_press steps cw Wire.Right
  else repeat_press steps ccw Wire.Left

(* Box 3's position 0 holds 0x0351: the hand never passes over it there. *)
let avoid box = if box = ace_box then [ 0 ] else []

let hand_to steps ~box ~from ~to_ =
  match Box_hand.path ~avoid:(avoid box) ~from ~to_ () with
  | Ok presses ->
      List.iter steps.press presses;
      Ok ()
  | Error e -> fail "box_hand_no_path" (Printf.sprintf "Box %d: %s" box e)

let from_title_to_pos steps ~box pos =
  hand_to steps ~box ~from:Box_hand.Title ~to_:(Box_hand.Slot pos)

let from_pos_to_title steps ~box pos =
  hand_to steps ~box ~from:(Box_hand.Slot pos) ~to_:Box_hand.Title

let rec read_species_retry steps tries =
  match steps.read_species () with
  | Some _ as s -> s
  | None when tries > 1 -> read_species_retry steps (tries - 1)
  | None -> None

let rec read_menu_retry steps tries =
  match steps.read_menu_row0 () with
  | Some _ as s -> s
  | None when tries > 1 -> read_menu_retry steps (tries - 1)
  | None -> None

let expect_species steps ~cause ~where want =
  match read_species_retry steps species_reads with
  | Some got when got = want -> Ok ()
  | Some got ->
      fail cause (Printf.sprintf "%s: expected %s, read %s" where want got)
  | None ->
      fail cause (Printf.sprintf "%s: expected %s, PKMN DATA unread" where want)

let expect_grab_menu steps ~where =
  match read_menu_retry steps menu_reads with
  | Some "MOVE" -> Ok ()
  | Some other ->
      steps.press Wire.B;
      fail "move_menu_unexpected"
        (Printf.sprintf "%s: expected MOVE menu, read %S" where other)
  | None ->
      steps.press Wire.B;
      fail "move_menu_unexpected"
        (Printf.sprintf "%s: Pokémon menu did not read" where)

let expect_place_menu steps ~where =
  match read_menu_retry steps menu_reads with
  | Some "PLACE" -> Ok ()
  | Some "SHIFT" ->
      steps.press Wire.B;
      fail "move_slot_occupied"
        (Printf.sprintf "%s: target slot is occupied (SHIFT refused)" where)
  | Some other ->
      steps.press Wire.B;
      fail "move_menu_unexpected"
        (Printf.sprintf "%s: expected PLACE menu, read %S" where other)
  | None ->
      steps.press Wire.B;
      fail "move_menu_unexpected"
        (Printf.sprintf "%s: target slot menu did not read" where)

let slot_str (s : P.slot) = Printf.sprintf "Box %d pos %d" s.box (s.pos + 1)

let do_move ~log steps cur_box (mv : P.move) =
  let src = slot_str mv.from and dst = slot_str mv.to_ in
  scroll_title steps ~from:cur_box ~to_:mv.from.box;
  let* () = from_title_to_pos steps ~box:mv.from.box mv.from.pos in
  let* () =
    expect_species steps ~cause:"move_species_mismatch" ~where:src mv.species
  in
  steps.press Wire.A;
  let* () = expect_grab_menu steps ~where:src in
  steps.press Wire.A;
  let* () = from_pos_to_title steps ~box:mv.from.box mv.from.pos in
  scroll_title steps ~from:mv.from.box ~to_:mv.to_.box;
  let* () = from_title_to_pos steps ~box:mv.to_.box mv.to_.pos in
  steps.press Wire.A;
  let* () = expect_place_menu steps ~where:dst in
  steps.press Wire.A;
  let* () =
    expect_species steps ~cause:"move_place_unconfirmed" ~where:dst mv.species
  in
  let* () = from_pos_to_title steps ~box:mv.to_.box mv.to_.pos in
  log (Printf.sprintf "PC move: %s %s -> %s." mv.species src dst);
  Ok mv.to_.box

let rec run_moves ~log steps cur_box = function
  | [] -> Ok cur_box
  | mv :: rest ->
      let* next_box = do_move ~log steps cur_box mv in
      run_moves ~log steps next_box rest

let run ~log steps ?intake_box moves =
  if moves = [] && intake_box = None then Ok ()
  else (
    steps.open_move_pokemon ();
    steps.press Wire.Up;
    let* () = find_box1 steps (total_boxes - 1) in
    let* last_box = run_moves ~log steps 1 moves in
    Option.iter (fun b -> scroll_title steps ~from:last_box ~to_:b) intake_box;
    steps.close ();
    Ok ())

(* Live game steps over MOVE POKéMON. *)
let hold_ms = 100
let hand_ms = 400
let scroll_ms = 1000
let menu_ms = 600
let look_timeout_ms = 1000
let again_ms = 500
let mon_menu_candidates = [ "MOVE"; "PLACE"; "SHIFT" ]

let press_wait ms b =
  ignore (Effects.submit [ M.hold ~hold_ms ~cooldown_ms:ms b ])

let press_button b =
  match b with
  | Wire.A | Wire.B -> press_wait menu_ms b
  | Wire.Left | Wire.Right -> press_wait scroll_ms b
  | _ -> press_wait hand_ms b

let live_is_stars () =
  Effects.with_probes Box_wallpaper.probes (fun () ->
      match Effects.await ~timeout_ms:look_timeout_ms (fun _ -> true) with
      | Holds m -> Option.value ~default:false (Box_wallpaper.stars m)
      | Timeout -> false)

let new_game_name b = Printf.sprintf "BOX%d" b

let new_game_boxes =
  List.init total_boxes (fun i -> (new_game_name (i + 1), i + 1))

let new_game_names = List.map fst new_game_boxes

let read_row0_line line =
  match
    Text.Line_reading.read (Text_data.glyphs ()) line mon_menu_candidates
  with
  | Ok (Read { text; _ }) -> Some text
  | Ok (No_match _) | Error _ -> None

(* PC Pokémon menus are bottom-aligned: MOVE/SHIFT have 6 rows (top at row -1
   relative to 5-row WITHDRAW), PLACE/CANCEL has 2 rows (top at row 3). *)
let row0_lines =
  [
    Text.Text_lines.pc_withdraw_menu_row (-1);
    Text.Text_lines.pc_mon_menu_row (-1);
    Text.Text_lines.pc_mon_menu_row 3;
    Text.Text_lines.pc_withdraw_menu_row 3;
    Text.Text_lines.pc_mon_menu_row 0;
    Text.Text_lines.pc_withdraw_menu_row 0;
  ]

let live_read_menu_row0 () = List.find_map read_row0_line row0_lines

let live_title_box (box : Ace_trigger.game_steps) () =
  Option.bind (box.read_title new_game_names) (fun name ->
      List.assoc_opt name new_game_boxes)

let wait_again () = ignore (Effects.submit [ Wire.Wait { wait_ms = again_ms } ])

let screen_game_steps ~log =
  let box = Ace_trigger.screen_game_steps ~log in
  {
    open_move_pokemon = box.open_move_pokemon;
    press = press_button;
    is_stars = live_is_stars;
    title_box = live_title_box box;
    wait_again;
    read_species = Pc_deposit.species_shown;
    read_menu_row0 = live_read_menu_row0;
    close = box.close;
  }

let decode_moves ~where args =
  let* raw = Json_field.list_opt ~where "moves" args in
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | j :: rest ->
        let* mv = P.move_of_json ~where:(where ^ "moves: ") j in
        go (mv :: acc) rest
  in
  go [] (Option.value raw ~default:[])

let decode_intake ~where args =
  if not (Json_field.has "intake_box" args) then Ok None
  else
    let* b = Json_field.int ~where "intake_box" args in
    if b < 1 || b > total_boxes then
      Json_field.error "%sintake_box is %d, not 1..%d" where b total_boxes
    else Ok (Some b)

let decode ~where args =
  let* moves = decode_moves ~where args in
  let* intake_box = decode_intake ~where args in
  Ok (moves, intake_box)

let move_pokemon ~log (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Action_args.decode ~action:"move_pokemon" decode args)
    (fun (moves, intake_box) ->
      M.run (fun () ->
          M.raise_error (run ~log (screen_game_steps ~log) ?intake_box moves)))

let handlers ~log = [ ("move_pokemon", move_pokemon ~log) ]
