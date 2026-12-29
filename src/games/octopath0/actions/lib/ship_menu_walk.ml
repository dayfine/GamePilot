module Menu = Octopath0_readers.Ship_menu

type game_steps = Menu.t Game_screen.game_steps

let ( let* ) = Result.bind
let page_ms = 3000
let move_ms = 1000
let most_opens = 3
let most_backs = 5
let most_moves = 12
let on page (s : Menu.t) = s.page = Some page

let expect (steps : game_steps) ~what holds =
  match steps.await ~timeout_ms:page_ms holds with
  | Some s -> Ok s
  | None -> Error (what ^ " does not show")

let rec open_within (steps : game_steps) ~presses =
  steps.press Wire.X;
  match steps.await ~timeout_ms:page_ms (on Main) with
  | Some _ -> Ok ()
  | None when presses = 0 -> Error "the ship's menu does not open"
  | None -> open_within steps ~presses:(presses - 1)

let open_menu = open_within ~presses:most_opens

let rec back_within (steps : game_steps) ~presses =
  let in_menu (s : Menu.t) = s.page <> None in
  match steps.await ~timeout_ms:page_ms in_menu with
  | Some { page = Some Main; _ } -> Ok ()
  | Some _ when presses > 0 ->
      steps.press Wire.B;
      steps.wait move_ms;
      back_within steps ~presses:(presses - 1)
  | Some _ | None -> Error "the main menu does not come back"

let back_to_main = back_within ~presses:most_backs

let close_menu (steps : game_steps) =
  let* () = back_to_main steps in
  steps.press Wire.B;
  let closed (s : Menu.t) = s.page = None in
  Result.map ignore (expect steps ~what:"the ship behind the menu" closed)

let move (steps : game_steps) ~what ~read ~toward target =
  let rec go moves =
    let* s = expect steps ~what (fun s -> read s <> None) in
    match read s with
    | Some here when here = target -> Ok ()
    | Some here when moves > 0 ->
        steps.press (toward here);
        let moved s = read s <> None && read s <> Some here in
        ignore (steps.await ~timeout_ms:move_ms moved : Menu.t option);
        go (moves - 1)
    | Some _ | None -> Error (what ^ " does not get where it should")
  in
  go most_moves
