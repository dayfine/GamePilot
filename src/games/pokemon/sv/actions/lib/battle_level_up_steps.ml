(* A cancelling policy gets B held over the backdrop before the scene (the
   fork's battles never press B). Skip Move Learning does not cover an
   evolution's move: a member with four is asked to forget one, over a choice
   {!Sv_readers.Yes_no} cannot read. The decline takes "Keep current moves";
   an A meant for the message before can take "Forget a move" as the choice
   shows, and the list is then left by its last row, the move offered. *)

module Input = Story_input
module L = Pokemon_battle.Level_up
module P = Pokemon_battle.Level_up_policy
module Scene = Sv_readers.Evolution_scene
module Choice = Sv_readers.Move_learn_choice

type screen = {
  scene : Scene.t;
  dialog : Sv_readers.Dialog_box.t;
  yes_no : bool;
  choice : Choice.t;
  forget_cursor : int option;
}

type timing = {
  ended_ms : int;
  look_ms : int;
  second_prompt_ms : int;
  cursor_ms : int;
}

let timing =
  {
    ended_ms = 1_500;
    look_ms = 60_000;
    second_prompt_ms = 2_000;
    cursor_ms = 2_000;
  }

(* The list to forget from: rows 0-3 the known moves, row 4 the one offered. *)
let offered_row = 4
let party_size = 6

let party =
  List.init party_size (fun i : L.member ->
      { slot = i + 1; species = ""; nickname = None })

let policy = P.for_everyone { P.decline_all with evolve = true }

(* B held for most of each second while a cancelled scene's backdrop shows. *)
let cancel_press : Input.press_timing = { hold = 800; release = 200 }

type game_steps = {
  read_screen : unit -> screen;
  submit : Input.submit;
  now : unit -> float;
}

let prompt s =
  (s.yes_no || s.choice <> Choice.Not_shown)
  && s.dialog <> Sv_readers.Dialog_box.No_dialog

let follows_member : L.look -> bool = function
  | Evolving _ | Move_prompt | Forget_list | Exp _ -> true
  | Stats _ | Back | Timed_out -> false

(* A Yes/No or a list to forget from that follows no scene or other question
   is first told as the next member's EXP ([Exp None]): Level_up gives a
   question to the member whose screens came before it, and SV's EXP lines
   were in the battle. *)
let look ~(last : L.look) s : L.look =
  let asked : L.look option =
    if prompt s then Some Move_prompt
    else if s.forget_cursor <> None then Some Forget_list
    else None
  in
  match asked with
  | None -> if s.scene <> Scene.Not_shown then Evolving None else Back
  | Some q -> if follows_member last then q else Exp None

(* [last]: what [next] last reported. *)
let next r last () =
  let l = look ~last:!last (r.read_screen ()) in
  last := l;
  l

let elapsed r since ms = r.now () -. since >= float_of_int ms

(* A presses the scene's messages on without stopping it. *)
let rec through_scene r ~cancel ~start ~gone_since =
  let s = r.read_screen () in
  if prompt s then L.Continues
  else if elapsed r start timing.look_ms then L.Ended
  else
    match (s.scene, gone_since) with
    | Scene.Not_shown, Some t when elapsed r t timing.ended_ms -> L.Ended
    | Scene.Not_shown, _ ->
        let since = Option.value gone_since ~default:(r.now ()) in
        Input.wait r.submit Input.poll_ms;
        through_scene r ~cancel ~start ~gone_since:(Some since)
    | Scene.Before, _ when cancel ->
        Input.press_with cancel_press r.submit Wire.B;
        through_scene r ~cancel ~start ~gone_since:None
    | (Scene.Before | Scene.Lit), _ ->
        Input.press r.submit Wire.A;
        through_scene r ~cancel ~start ~gone_since:None

let evolution r ~cancel =
  through_scene r ~cancel ~start:(r.now ()) ~gone_since:None

let wait_for r ~timeout_ms check =
  Input.wait_for ~submit:r.submit ~now:r.now ~read:r.read_screen ~timeout_ms
    check

(* The lower answer ("Keep current moves", No) chosen: Down onto it and A
   once {!Choice} reads it there; B when it reads neither answer (a Yes/No
   only {!Sv_readers.Yes_no} sees) or the cursor did not move. *)
let choose_keep r =
  let on_keep s = s.choice = Choice.On_keep in
  match (r.read_screen ()).choice with
  | Choice.On_keep -> Input.press r.submit Wire.A
  | Choice.Not_shown -> Input.press r.submit Wire.B
  | Choice.On_forget -> (
      Input.press r.submit Wire.Down;
      match wait_for r ~timeout_ms:timing.cursor_ms on_keep with
      | Some _ -> Input.press r.submit Wire.A
      | None -> Input.press r.submit Wire.B)

(* The lower answer; once that question has gone, Yes (A) to a second one
   ("give up on learning?") if it shows within [second_prompt_ms]. *)
let decline r () =
  choose_keep r;
  match wait_for r ~timeout_ms:timing.look_ms (fun s -> not (prompt s)) with
  | None -> false
  | Some _ ->
      (match wait_for r ~timeout_ms:timing.second_prompt_ms prompt with
      | Some _ -> Input.press r.submit Wire.A
      | None -> ());
      true

let on_list s = s.forget_cursor <> None

(* Down until the list's cursor reads on [row], at most [presses] times. *)
let rec cursor_to r ~row ~presses =
  match (r.read_screen ()).forget_cursor with
  | Some c when c = row -> true
  | Some _ when presses > 0 ->
      Input.press r.submit Wire.Down;
      cursor_to r ~row ~presses:(presses - 1)
  | _ -> false

(* The offered move, the list's last row, chosen as the move to forget: the
   member keeps its four. Yes (A) to a question that follows ("give up on
   learning?"), until neither the list nor a question shows. *)
let rec until_list_gone r ~start =
  let s = r.read_screen () in
  if not (on_list s || prompt s) then true
  else if elapsed r start timing.look_ms then false
  else (
    if prompt s then Input.press r.submit Wire.A
    else Input.wait r.submit Input.poll_ms;
    until_list_gone r ~start)

let leave_list r () =
  cursor_to r ~row:offered_row ~presses:(2 * offered_row)
  &&
  (Input.press r.submit Wire.A;
   until_list_gone r ~start:(r.now ()))

let unsupported log what () =
  log
    ("SV level up: " ^ what
   ^ " is not supported; set a plan's moves with remember_moves.");
  false

let make ~read_screen ~submit ~now ~log : L.game_steps =
  let r = { read_screen; submit; now } in
  {
    next = next r (ref L.Back);
    open_list = unsupported log "learning a move";
    read_list = (fun () -> { offered = None; known = [] });
    forget = (fun _ -> unsupported log "forgetting a move" ());
    leave_list = leave_list r;
    decline = decline r;
    evolution = evolution r;
    log;
  }
