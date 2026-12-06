module Input = Sv_actions.Story_input
module Dex = Sv_readers.Pokedex_screen

type screen = {
  dex : Dex.t;
  dialog : Sv_readers.Dialog_box.t;
  overworld : bool;
}

let nothing = { dex = Not_shown; dialog = No_dialog; overworld = false }

type game_steps = {
  read_screen : unit -> screen;
  submit : Input.submit;
  now : unit -> float;
  keep_frame : string -> unit;
  log : string -> unit;
}

type book_claim = { counts : Dex.counts; messages : int }

let ( let* ) = Result.bind

type timing = {
  screen_ms : int;  (** a screen a press opens *)
  settle_ms : int;  (** a book read the same twice, at most *)
  turn_ms : int;  (** R to the next book *)
  quiet_ms : int;  (** no message and no dot: the panel is done *)
  dot_alone_ms : int;  (** the dot with no message: stuck *)
  max_books : int;
  leave_presses : int;
}

let timing =
  {
    screen_ms = 5000;
    settle_ms = 3000;
    turn_ms = 4000;
    quiet_ms = 2000;
    dot_alone_ms = 12000;
    max_books = 12;
    leave_presses = 3;
  }

let failed detail = Error (Engine_run.Failure.cause "dex_rewards_failed" detail)

let wait_for steps ~timeout_ms test =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms test

let book_of s = match s.dex with Dex.Book b -> Some b | _ -> None
let is_book s = book_of s <> None

(* The first book read that holds [test]. *)
let wait_book steps ~timeout_ms test =
  Option.join
    (Input.wait_for ~submit:steps.submit ~now:steps.now
       ~read:(fun () -> book_of (steps.read_screen ()))
       ~timeout_ms
       (function Some b -> test b | None -> false))

let is_home s = match s.dex with Dex.Home _ -> true | _ -> false
let is_rewards s = match s.dex with Dex.Rewards _ -> true | _ -> false

(* A book read the same twice running (its counts read), or the last read
   when it does not settle. *)
let settled_book steps first =
  let deadline = steps.now () +. float_of_int timing.settle_ms in
  let rec go (last : Dex.book) =
    Input.wait steps.submit Input.poll_ms;
    match book_of (steps.read_screen ()) with
    | Some b
      when Dex.same_book b last && b.counts.caught <> None
           && b.counts.battled <> None ->
        b
    | Some b when steps.now () < deadline -> go b
    | Some b -> b
    | None when steps.now () < deadline -> go last
    | None -> last
  in
  go first

let open_dex steps =
  let s = steps.read_screen () in
  if is_home s || is_book s then Ok s
  else if not s.overworld then failed "the overworld does not show: no Minus"
  else (
    Input.press steps.submit Minus;
    match
      wait_for steps ~timeout_ms:timing.screen_ms (fun s ->
          is_home s || is_book s)
    with
    | Some s -> Ok s
    | None -> failed "Minus did not open the Pokédex")

let home_line (counts : Dex.counts) books =
  Printf.sprintf "Pokédex: %s, %d books on the shelf."
    (Dex.counts_to_string counts)
    books

let log_home steps = function
  | { dex = Dex.Home { counts; books }; _ } ->
      steps.log (home_line counts books)
  | _ -> steps.log "Pokédex: opened on a book, its home not read."

let first_book steps s =
  match book_of s with
  | Some b -> Ok (settled_book steps b)
  | None -> (
      Input.press steps.submit A;
      match wait_book steps ~timeout_ms:timing.screen_ms (fun _ -> true) with
      | Some b -> Ok (settled_book steps b)
      | None -> failed "A on the Pokédex's home opened no book")

let stuck ~book s =
  let what =
    if is_rewards s then "the rewards panel's dot" else "an unknown screen"
  in
  failed
    (Printf.sprintf "book %d: %s with no message for %d ms" book what
       timing.dot_alone_ms)

(* The panel's messages: one A each, read finished. *)
let rec press_messages steps ~book ~n ~since =
  let s = steps.read_screen () in
  let idle = steps.now () -. since in
  let waiting =
    match s.dex with Dex.Rewards r -> r.rewards_waiting | _ -> false
  in
  match s.dialog with
  | Finished ->
      steps.keep_frame
        (Printf.sprintf "dex-reward-book%d-%02d.png" book (n + 1));
      Input.press steps.submit A;
      press_messages steps ~book ~n:(n + 1) ~since:(steps.now ())
  | Printing ->
      Input.wait steps.submit Input.poll_ms;
      press_messages steps ~book ~n ~since:(steps.now ())
  | No_dialog
    when is_rewards s && (not waiting) && idle >= float_of_int timing.quiet_ms
    ->
      Ok n
  | No_dialog when idle >= float_of_int timing.dot_alone_ms -> stuck ~book s
  | No_dialog ->
      Input.wait steps.submit Input.poll_ms;
      press_messages steps ~book ~n ~since

let claim_panel steps ~book =
  Input.press steps.submit X;
  match wait_for steps ~timeout_ms:timing.screen_ms is_rewards with
  | None -> failed (Printf.sprintf "book %d: X opened no rewards panel" book)
  | Some _ -> (
      let* n = press_messages steps ~book ~n:0 ~since:(steps.now ()) in
      Input.press steps.submit B;
      match wait_for steps ~timeout_ms:timing.screen_ms is_book with
      | Some _ -> Ok n
      | None -> failed (Printf.sprintf "book %d: B did not go back to it" book))

let claim_book steps ~book (b : Dex.book) =
  let* messages = if b.rewards_waiting then claim_panel steps ~book else Ok 0 in
  steps.log
    (Printf.sprintf "Book %d (%s): %s." book
       (Dex.counts_to_string b.counts)
       (if b.rewards_waiting then
          Printf.sprintf "%d reward message(s) pressed through" messages
        else "no rewards waiting"));
  Ok { counts = b.counts; messages }

(* R and the next book, read settled; [None] when R stays on this one. *)
let next_book steps (current : Dex.book) =
  Input.press steps.submit R;
  Option.map (settled_book steps)
    (wait_book steps ~timeout_ms:timing.turn_ms (fun b ->
         not (Dex.same_book b current)))

let rec books steps ~first ~book current claims =
  let* claim = claim_book steps ~book current in
  let claims = claim :: claims in
  match next_book steps current with
  | None -> Ok (List.rev claims)
  | Some b when Dex.same_book b first -> Ok (List.rev claims)
  | Some _ when book >= timing.max_books ->
      failed
        (Printf.sprintf "%d books and the first has not come back"
           timing.max_books)
  | Some b -> books steps ~first ~book:(book + 1) b claims

let rec leave steps presses =
  let s = steps.read_screen () in
  if s.overworld && s.dex = Not_shown then Ok ()
  else if presses >= timing.leave_presses then
    failed "B did not leave the Pokédex to the overworld"
  else if s.dex = Not_shown then (
    Input.wait steps.submit Input.poll_ms;
    match
      wait_for steps ~timeout_ms:timing.screen_ms (fun s ->
          s.overworld || s.dex <> Not_shown)
    with
    | Some _ -> leave steps presses
    | None -> failed "neither the Pokédex nor the overworld shows")
  else (
    Input.press steps.submit B;
    ignore
      (wait_for steps ~timeout_ms:timing.screen_ms (fun s -> s.overworld)
        : screen option);
    leave steps (presses + 1))

let run steps =
  let* s = open_dex steps in
  log_home steps s;
  let* first = first_book steps s in
  let* claims = books steps ~first ~book:1 first [] in
  steps.log
    (Printf.sprintf "Pokédex rewards: %d book(s), %d reward message(s)."
       (List.length claims)
       (List.fold_left (fun n c -> n + c.messages) 0 claims));
  let* () = leave steps 0 in
  Ok claims
