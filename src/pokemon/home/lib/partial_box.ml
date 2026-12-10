module B = Box_view

let ( let* ) = Result.bind

(* The slots that move go as rectangles in Green Multi-Select mode, each
   holding no slot that stays: per row, the runs of columns between staying
   slots; consecutive rows with the same runs make one rectangle. Each is
   selected from its top left (A, Right, Down, A), carried to the other box and
   dropped there, keeping its shape. A check after each drop and a read of both
   boxes after the last, from row 0. A deposit starts with the cursor on HOME's
   box and ends on the game's; a return the other way round. On return, a mark
   read differently from the deposit is only logged. *)

type area = { top : int; left : int; bottom : int; right : int }

type game_steps = {
  read_marks : unit -> (B.slot list, string) result;
  read_occupied : B.pane -> (B.slot list, string) result;
  find_cursor : B.pane -> (B.slot, string) result;
  walk : Wire.button list -> unit;
  expect_cursor : B.slot -> (unit, string) result;
  select_area : area -> unit;
  carry : B.pane -> unit;
  drop : unit -> unit;
  await_drop : from:B.slot list -> into:B.slot list -> Home_message.drop;
  dismiss_message : unit -> bool;
  expect_moved :
    from:B.slot list -> into:B.slot list -> string -> (unit, string) result;
  log : string -> unit;
}

let unsaved = "; Pokémon HOME left open, unsaved"
let place (s : B.slot) = (s.row, s.col)
let has slots (row, col) = List.exists (fun s -> place s = (row, col)) slots

(* The runs of columns of [row] holding no slot of [stay]. *)
let runs ~stay row =
  let rec go col start acc =
    let close () =
      match start with Some s -> (s, col - 1) :: acc | None -> acc
    in
    if col = B.columns then List.rev (close ())
    else if has stay (row, col) then go (col + 1) None (close ())
    else go (col + 1) (if start = None then Some col else start) acc
  in
  go 0 None []

(* Rows with the same runs as the row before extend its areas. *)
let row_areas ~stay =
  let add acc row =
    let r = runs ~stay row in
    match acc with
    | (top, _, prev) :: rest when prev = r -> (top, row, r) :: rest
    | _ -> (row, row, r) :: acc
  in
  List.fold_left add [] (List.init B.slot_rows Fun.id)
  |> List.rev
  |> List.concat_map (fun (top, bottom, r) ->
         List.map (fun (left, right) -> { top; left; bottom; right }) r)

let inside a (row, col) =
  row >= a.top && row <= a.bottom && col >= a.left && col <= a.right

let areas ~stay ~move =
  List.filter
    (fun a -> List.exists (fun s -> inside a (place s)) move)
    (row_areas ~stay)

let selection a =
  (Wire.A :: List.init (a.right - a.left) (fun _ -> Wire.Right))
  @ List.init (a.bottom - a.top) (fun _ -> Wire.Down)
  @ [ Wire.A ]

let slot_number (s : B.slot) = string_of_int ((s.row * B.columns) + s.col + 1)

let slots_text = function
  | [] -> "none"
  | slots -> String.concat ", " (List.map slot_number slots)

let other : B.pane -> B.pane = function
  | Home_box -> Game_box
  | Game_box -> Home_box

let on pane slots =
  List.map (fun (s : B.slot) -> ({ s with pane } : B.slot)) slots

(* A drop that raises HOME's warning stays held until A after it. *)
let settle steps ~from ~into what =
  Home_message.settle_drop
    {
      await_drop = (fun () -> steps.await_drop ~from ~into);
      drop = steps.drop;
      dismiss = steps.dismiss_message;
      log = steps.log;
    }
    ~what

(* Walk to the area's top left on [from], select it, carry it across, drop it
   and check it landed. *)
let move_area steps ~(from : B.pane) ~what ~moving ~cursor a =
  let* at = steps.find_cursor cursor in
  let corner : B.slot = { pane = from; row = a.top; col = a.left } in
  steps.walk (Cursor_route.to_slot ~from:at ~target:corner);
  let* () = steps.expect_cursor corner in
  let src = List.filter (fun s -> inside a (place s)) (on from moving) in
  let dst = on (other from) src in
  steps.select_area a;
  steps.carry from;
  steps.drop ();
  let* () = settle steps ~from:src ~into:dst what in
  steps.expect_moved ~from:src ~into:dst
    (Printf.sprintf "%s: slots %s did not land%s" what (slots_text src) unsaved)

let rec move_all steps ~from ~what ~moving ~cursor = function
  | [] -> Ok ()
  | a :: rest ->
      let* () = move_area steps ~from ~what ~moving ~cursor a in
      move_all steps ~from ~what ~moving ~cursor:(other from) rest

let same a b =
  List.sort compare (List.map place a) = List.sort compare (List.map place b)

(* The hovered Pokémon's name tooltip and the cursor's arrow cover the slot
   above it, which then reads as a Pokémon: up to row 0 on [pane], where they
   cover only the box's name. *)
let to_top_row steps pane =
  let* at = steps.find_cursor pane in
  let top : B.slot = { at with row = 0 } in
  steps.walk (Cursor_route.to_slot ~from:at ~target:top);
  steps.expect_cursor top

(* Both boxes read as [want_home] and [want_game] after the last drop, the
   cursor on [pane]. *)
let check_boxes steps ~pane ~what ~want_home ~want_game =
  let* () = to_top_row steps pane in
  let* home = steps.read_occupied Home_box in
  let* game = steps.read_occupied Game_box in
  if same home want_home && same game want_game then Ok ()
  else
    Error
      (Printf.sprintf
         "%s: HOME's box holds slots %s and the game's %s, not %s and %s%s" what
         (slots_text home) (slots_text game) (slots_text want_home)
         (slots_text want_game) unsaved)

let all_marked home_box =
  Printf.sprintf
    "every Pokémon in HOME box %d shows the no-entry mark: nothing to move%s"
    home_box unsaved

let moving_of ~stay occupied =
  List.filter (fun s -> not (has stay (place s))) occupied

let deposit_note ~marks ~home_box ~game_box ~moving found =
  Printf.sprintf
    "HOME box %d: slots %s show the no-entry mark and stay; the other %d \
     Pokémon go to game box %d in %d groups."
    home_box (slots_text marks) (List.length moving) game_box
    (List.length found)

let deposit_rest steps ~marks ~home_box ~game_box ~stay moving =
  let found = areas ~stay:marks ~move:moving in
  let what =
    Printf.sprintf "the deposit of HOME %d into game box %d" home_box game_box
  in
  steps.log (deposit_note ~marks ~home_box ~game_box ~moving found);
  let* () =
    move_all steps ~from:Home_box ~what ~moving ~cursor:Home_box found
  in
  check_boxes steps ~pane:Game_box ~what ~want_home:stay ~want_game:moving

let deposit steps ~marks ~home_box ~game_box =
  let* occupied = steps.read_occupied Home_box in
  let stay = List.filter (fun s -> has marks (place s)) occupied in
  match moving_of ~stay:marks occupied with
  | [] -> Error (all_marked home_box)
  | moving -> deposit_rest steps ~marks ~home_box ~game_box ~stay moving

let deposited steps =
  let* marks = steps.read_marks () in
  let* home = steps.read_occupied Home_box in
  let* game = steps.read_occupied Game_box in
  Ok
    (home <> [] && game <> []
    && List.for_all (fun s -> has marks (place s)) home
    && not (List.exists (fun s -> has home (place s)) game))

let marks_note ~home_box ~stay marks =
  Printf.sprintf
    "HOME box %d's no-entry marks now read on slots %s; returning around slots \
     %s, the Pokémon that stayed."
    home_box (slots_text marks) (slots_text stay)

let log_marks steps ~home_box ~stay =
  match steps.read_marks () with
  | Ok marks when same marks stay -> ()
  | Ok marks -> steps.log (marks_note ~home_box ~stay marks)
  | Error e -> steps.log ("HOME's marks unread before the return: " ^ e)

let both_hold ~what slots =
  Printf.sprintf "%s: both boxes hold slots %s%s" what (slots_text slots)
    unsaved

let refuse_return ~what ~game_box ~stay coming =
  let both = List.filter (fun s -> has stay (place s)) coming in
  if coming = [] then
    Some
      (Printf.sprintf "game box %d is empty before return%s" game_box unsaved)
  else if both <> [] then Some (both_hold ~what both)
  else None

let return steps ~home_box ~game_box =
  let* stay = steps.read_occupied Home_box in
  let* coming = steps.read_occupied Game_box in
  let what =
    Printf.sprintf "the return of game box %d into HOME %d" game_box home_box
  in
  match refuse_return ~what ~game_box ~stay coming with
  | Some e -> Error e
  | None ->
      log_marks steps ~home_box ~stay;
      let found = areas ~stay ~move:coming in
      let* () =
        move_all steps ~from:Game_box ~what ~moving:coming ~cursor:Game_box
          found
      in
      check_boxes steps ~pane:Home_box ~what ~want_home:(stay @ coming)
        ~want_game:[]

(* Live console steps. *)
let read_ms = 2000
let settle_ms = 500
let confirm_ms = 300

(* The pane's slots [test] picks, once every slot reads ([known]). *)
let read_slots pane ~known test =
  let slots = B.all_slots pane in
  match
    Effects.await ~timeout_ms:read_ms (fun m -> List.for_all (known m) slots)
  with
  | Holds m -> Some (List.filter (test m) slots)
  | Timeout -> None

let steady ~what pane ~known test =
  Switch.Switch_presses.wait settle_ms;
  let first = read_slots pane ~known test in
  Switch.Switch_presses.wait confirm_ms;
  match (first, read_slots pane ~known test) with
  | Some a, Some b when a = b -> Ok a
  | _ -> Error (Printf.sprintf "%s did not read steadily%s" what unsaved)

let mark_read m s =
  Option.is_some (No_entry_mark.score m s)
  && Option.is_some (No_entry_mark.shield_score m s)

let slot_read m s = B.empty m s || B.occupied m s

let landed m ~from ~into =
  List.for_all (B.empty m) from && List.for_all (B.occupied m) into

let await_drop ~from ~into =
  match
    Effects.await ~timeout_ms:read_ms (fun m ->
        Home_menus.message_box m || landed m ~from ~into)
  with
  | Holds m ->
      if Home_menus.message_box m then Home_message.message m else Landed
  | Timeout -> Not_landed

let expect_moved ~from ~into msg =
  match Effects.await ~timeout_ms:read_ms (landed ~from ~into) with
  | Holds _ -> Ok ()
  | Timeout -> Error msg

let live_game_steps ~log =
  {
    read_marks =
      (fun () ->
        steady ~what:"HOME's no-entry marks" Home_box ~known:mark_read
          No_entry_mark.no_entry);
    read_occupied =
      (fun pane -> steady ~what:"a box" pane ~known:slot_read B.occupied);
    find_cursor = Box_pane.find_cursor;
    walk = Box_pane.walk;
    expect_cursor = Box_pane.expect_cursor;
    select_area = (fun a -> Box_pane.select (selection a));
    carry =
      (function
      | Home_box -> Box_pane.to_game_pane ()
      | Game_box -> Box_pane.to_home_pane ());
    drop = Box_pane.drop_box;
    await_drop;
    dismiss_message = Home_message.dismiss;
    expect_moved;
    log;
  }
