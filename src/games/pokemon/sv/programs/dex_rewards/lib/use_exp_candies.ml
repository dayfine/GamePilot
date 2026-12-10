module Input = Sv_actions.Story_input
module Bag = Sv_readers.Bag_screen
module Menu = Sv_readers.Menu_rows
module L = Pokemon_battle.Level_up

type screen = {
  menu : Menu.t option;
  bag : Bag.t;
  dialog : Sv_readers.Dialog_box.t;
  yes_no : Sv_readers.Yes_no.t;
  overworld : bool;
}

let nothing =
  {
    menu = None;
    bag = Bag.closed;
    dialog = No_dialog;
    yes_no = Not_shown;
    overworld = false;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Input.submit;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind
let max_uses = 10

type timing = {
  menu_ms : int;  (** X to the main menu *)
  move_ms : int;  (** a cursor move read *)
  screen_ms : int;  (** a screen a press opens *)
  quantity_ms : int;  (** Down on the quantity box, before its A *)
  max_moves : int;  (** cursor moves to one place *)
  menu_tries : int;
  leave_presses : int;
}

let timing =
  {
    menu_ms = 4000;
    move_ms = 2000;
    screen_ms = 4000;
    quantity_ms = 500;
    max_moves = 10;
    menu_tries = 3;
    leave_presses = 4;
  }

let failed detail = Error (Engine_run.Failure.cause "exp_candies_failed" detail)

let wait_for steps ~timeout_ms test =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms test

let bag_open s = s.bag.pocket <> None

let level_screen s : Candy_level_up_steps.screen =
  { dialog = s.dialog; yes_no = s.yes_no; bag = s.bag }

let ready s = Candy_level_up_steps.list_ready (level_screen s)

(* Press [button] while [at] reads somewhere other than [goal], one press per
   change read; [Ok] once there. *)
let rec move steps ~what ~at ~goal ~button moves =
  let s = steps.read_screen () in
  match at s with
  | Some p when p = goal -> Ok s
  | Some p when moves < timing.max_moves -> (
      Input.press steps.submit (button p);
      match
        wait_for steps ~timeout_ms:timing.move_ms (fun s -> at s <> Some p)
      with
      | Some _ -> move steps ~what ~at ~goal ~button (moves + 1)
      | None -> failed (what ^ ": the cursor did not move"))
  | Some _ ->
      failed (what ^ ": not there after " ^ string_of_int moves ^ " moves")
  | None -> failed (what ^ ": not read")

let rec open_menu steps tries =
  let s = steps.read_screen () in
  if s.menu <> None || bag_open s then Ok s
  else if tries >= timing.menu_tries then failed "X did not open the main menu"
  else if not s.overworld then
    match
      wait_for steps ~timeout_ms:timing.menu_ms (fun s ->
          s.overworld || s.menu <> None || bag_open s)
    with
    | Some _ -> open_menu steps (tries + 1)
    | None -> failed "neither the overworld nor the main menu shows"
  else (
    Input.press steps.submit X;
    ignore
      (wait_for steps ~timeout_ms:timing.menu_ms (fun s -> s.menu <> None)
        : screen option);
    open_menu steps (tries + 1))

(* The menu's cursor as a place: the party column before the rows, so the
   fork's move to the list (Right) comes first. *)
let menu_place s =
  match s.menu with
  | Some (Party _) -> Some (-1)
  | Some (Row r) -> Some r
  | None -> None

let open_bag steps =
  let* s = open_menu steps 0 in
  if bag_open s then Ok ()
  else
    let* _ =
      move steps ~what:"the main menu's Bag" ~at:menu_place ~goal:Menu.bag_row
        ~button:(fun p -> if p < 0 then Wire.Right else Up)
        0
    in
    Input.press steps.submit A;
    match wait_for steps ~timeout_ms:timing.screen_ms bag_open with
    | Some _ -> Ok ()
    | None -> failed "A on the Bag row opened no Bag"

let to_other_items steps =
  let* _ =
    move steps ~what:"the Other Items pocket"
      ~at:(fun s -> s.bag.pocket)
      ~goal:Bag.other_items
      ~button:(fun p -> if p < Bag.other_items then Wire.Right else Left)
      0
  in
  Ok ()

let expect steps ~what test =
  match wait_for steps ~timeout_ms:timing.screen_ms test with
  | Some s -> Ok s
  | None -> failed (what ^ " did not show")

(* A on the top candy to the quantity confirmed, or to the message a use
   without a quantity box starts with. *)
let pick steps ~slot =
  Input.press steps.submit A;
  let* _ =
    expect steps ~what:"the submenu on Use" (fun s -> s.bag.submenu_on_use)
  in
  Input.press steps.submit A;
  let* _ =
    expect steps ~what:"the party column" (fun s -> s.bag.party_cursor <> None)
  in
  let* _ =
    move steps
      ~what:("party slot " ^ string_of_int slot)
      ~at:(fun s -> s.bag.party_cursor)
      ~goal:slot
      ~button:(fun p -> if p < slot then Wire.Down else Up)
      0
  in
  Input.press steps.submit A;
  let* s =
    expect steps ~what:"the quantity box or a message" (fun s ->
        s.bag.quantity_box || (s.dialog = Finished && s.bag.party_cursor = None))
  in
  if s.bag.quantity_box then (
    Input.press steps.submit Down;
    Input.wait steps.submit timing.quantity_ms;
    Input.press steps.submit A);
  Ok ()

let policy =
  Pokemon_battle.Level_up_policy.for_everyone
    { Pokemon_battle.Level_up_policy.decline_all with evolve = true }

let use_top steps ~slot ~n =
  let* () = pick steps ~slot in
  let level_steps =
    Candy_level_up_steps.make
      ~read_screen:(fun () -> level_screen (steps.read_screen ()))
      ~submit:steps.submit ~now:steps.now ~log:steps.log ~slot
  in
  let member : L.member =
    { slot; species = "exp-candy-member"; nickname = None }
  in
  match L.run level_steps policy ~members:[ member ] with
  | Ok [ outcome ] ->
      steps.log
        (Printf.sprintf "Exp. Candy use %d on slot %d: evolution %s." n slot
           (L.evolution_name outcome.evolution));
      Ok outcome
  | Ok _ -> failed "a use levelled no member"
  | Error e -> failed (Printf.sprintf "use %d: %s" n e)

let rec uses steps ~slot done_ =
  let n = List.length done_ + 1 in
  let* s = expect steps ~what:"the Bag's list on Other Items" ready in
  let* s =
    if s.bag.row = Some 0 then Ok s
    else
      move steps ~what:"the top row"
        ~at:(fun s -> s.bag.row)
        ~goal:0
        ~button:(fun _ -> Wire.Up)
        0
  in
  if not s.bag.top_candy then Ok (List.rev done_)
  else if n > max_uses then
    failed (Printf.sprintf "an Exp. Candy still on top after %d uses" max_uses)
  else
    let* outcome = use_top steps ~slot ~n in
    uses steps ~slot (outcome :: done_)

let rec leave steps presses =
  let s = steps.read_screen () in
  if s.overworld && s.menu = None && not (bag_open s) then Ok ()
  else if presses >= timing.leave_presses then
    failed "B did not leave the Bag and the menu"
  else if s.menu = None && not (bag_open s) then
    match
      wait_for steps ~timeout_ms:timing.screen_ms (fun s ->
          s.overworld || s.menu <> None || bag_open s)
    with
    | Some _ -> leave steps (presses + 1)
    | None -> failed "neither the Bag, the menu nor the overworld shows"
  else (
    Input.press steps.submit B;
    ignore
      (wait_for steps ~timeout_ms:timing.screen_ms (fun s ->
           s.overworld && s.menu = None)
        : screen option);
    leave steps (presses + 1))

let run steps ~slot =
  let* () = open_bag steps in
  let* () = to_other_items steps in
  let* outcomes = uses steps ~slot [] in
  steps.log
    (Printf.sprintf "Exp. Candies: %d use(s) on slot %d%s."
       (List.length outcomes) slot
       (if outcomes = [] then " (none in the Bag)" else ""));
  let* () = leave steps 0 in
  Ok outcomes
