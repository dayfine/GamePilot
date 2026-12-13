module B = Box_view
module G = Group_move

let ( let* ) = Result.bind

(* The slots that move go as rectangles in Green Multi-Select mode, each
   holding no slot that stays: per row, the runs of columns between staying
   slots; consecutive rows with the same runs make one rectangle. Each is
   selected from its top left (A, Right, Down, A), carried to the other box and
   dropped there, keeping its shape. A check after each drop and a read of both
   boxes after the last, from row 0. A deposit starts with the cursor on HOME's
   box and ends on the game's; a return the other way round, around the
   Pokémon that stayed (marked or refused), read again. *)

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
  cancel_hold : unit -> unit;
  expect_moved :
    from:B.slot list -> into:B.slot list -> string -> (unit, string) result;
  log : string -> unit;
}

type deposit_outcome = {
  entered : B.slot list;
  marked : B.slot list;
  refused : B.slot list;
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

let slots_text = G.slots_text
let other = G.other
let on = G.on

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

(* The cursor read on [pane], else on the other box (after HOME put a refused
   group back). *)
let find_cursor steps pane =
  match steps.find_cursor pane with
  | Ok at -> Ok at
  | Error _ -> steps.find_cursor (other pane)

let in_area a slots = List.filter (fun s -> inside a (place s)) slots

(* Walk to the area's top left on [from], select it, carry it across, drop it
   and settle the drop. *)
let drop_area steps ~(from : B.pane) ~what ~moving ~cursor a () =
  let* at = find_cursor steps cursor in
  let corner : B.slot = { pane = from; row = a.top; col = a.left } in
  steps.walk (Cursor_route.to_slot ~from:at ~target:corner);
  let* () = steps.expect_cursor corner in
  let src = in_area a (on from moving) in
  steps.select_area a;
  steps.carry from;
  steps.drop ();
  settle steps ~from:src ~into:(on (other from) src) what

let single (s : B.slot) =
  { top = s.row; left = s.col; bottom = s.row; right = s.col }

let group_steps steps ~what : G.game_steps =
  {
    drop_single =
      (fun s ->
        drop_area steps ~from:s.pane ~what ~moving:[ s ] ~cursor:(other s.pane)
          (single s) ());
    expect_moved = steps.expect_moved;
    dismiss_message = steps.dismiss_message;
    cancel_hold = steps.cancel_hold;
    log = steps.log;
  }

(* The slots HOME refused, which stayed. *)
let move_area steps ~from ~what ~moving ~cursor a =
  G.move (group_steps steps ~what) ~what
    ~drop:(drop_area steps ~from ~what ~moving ~cursor a)
    (in_area a (on from moving))

let rec move_all steps ~from ~what ~moving ~cursor refused = function
  | [] -> Ok refused
  | a :: rest ->
      let* r = move_area steps ~from ~what ~moving ~cursor a in
      move_all steps ~from ~what ~moving ~cursor:(other from) (refused @ r) rest

let same a b =
  List.sort compare (List.map place a) = List.sort compare (List.map place b)

(* The hovered Pokémon's name tooltip and the cursor's arrow cover the slot
   above it, which then reads as a Pokémon: up to row 0 on [pane], where they
   cover only the box's name. *)
let to_top_row steps pane =
  let* at = find_cursor steps pane in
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

let deposit_what ~home_box ~game_box =
  Printf.sprintf "the deposit of HOME %d into game box %d" home_box game_box

let refused_note ~home_box refused =
  Printf.sprintf
    "HOME box %d: HOME refused slots %s; they stay, as marked Pokémon do."
    home_box (slots_text refused)

let all_refused home_box =
  Printf.sprintf "HOME refused every Pokémon it was given from HOME box %d%s"
    home_box unsaved

(* The slots HOME refused stay with [stay]; the rest of [moving] landed. *)
let finish_deposit steps ~what ~home_box ~stay ~moving refused =
  if refused <> [] then steps.log (refused_note ~home_box refused);
  match moving_of ~stay:refused moving with
  | [] -> Error (all_refused home_box)
  | landed ->
      let* () =
        check_boxes steps ~pane:Game_box ~what ~want_home:(stay @ refused)
          ~want_game:landed
      in
      Ok { entered = landed; marked = stay; refused }

let deposit_rest steps ~marks ~home_box ~game_box ~stay moving =
  let found = areas ~stay:marks ~move:moving in
  let what = deposit_what ~home_box ~game_box in
  steps.log (deposit_note ~marks ~home_box ~game_box ~moving found);
  let* refused =
    move_all steps ~from:Home_box ~what ~moving ~cursor:Home_box [] found
  in
  finish_deposit steps ~what ~home_box ~stay ~moving refused

let deposit steps ~marks ~home_box ~game_box =
  let* occupied = steps.read_occupied Home_box in
  let stay = List.filter (fun s -> has marks (place s)) occupied in
  match moving_of ~stay:marks occupied with
  | [] -> Error (all_marked home_box)
  | moving -> deposit_rest steps ~marks ~home_box ~game_box ~stay moving

let refused_box ~home_box ~game_box =
  Printf.sprintf
    "HOME refuses HOME box %d's whole box in game box %d: put back; moving its \
     Pokémon one at a time."
    home_box game_box

let deposit_refused_box steps ~home_box ~game_box =
  let what = deposit_what ~home_box ~game_box in
  let g = group_steps steps ~what in
  let back () =
    let* game = steps.read_occupied Game_box in
    if game = [] then Ok ()
    else
      Error
        (Printf.sprintf "%s: the refused box did not go back%s" what unsaved)
  in
  let* () = G.put_back g ~what ~back in
  let* moving = steps.read_occupied Home_box in
  steps.log (refused_box ~home_box ~game_box);
  let* refused = G.singles g ~what moving in
  finish_deposit steps ~what ~home_box ~stay:[] ~moving refused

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
     %s, the Pokémon that stayed (marked or refused)."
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
      let* _ =
        move_all steps ~from:Game_box ~what ~moving:coming ~cursor:Game_box []
          found
      in
      check_boxes steps ~pane:Home_box ~what ~want_home:(stay @ coming)
        ~want_game:[]
