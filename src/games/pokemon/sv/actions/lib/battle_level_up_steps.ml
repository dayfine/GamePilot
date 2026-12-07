module Input = Story_input
module L = Pokemon_battle.Level_up
module P = Pokemon_battle.Level_up_policy
module Scene = Sv_readers.Evolution_scene

type screen = {
  scene : Scene.t;
  dialog : Sv_readers.Dialog_box.t;
  yes_no : bool;
}

type timing = { ended_ms : int; look_ms : int; second_prompt_ms : int }

let timing = { ended_ms = 1_500; look_ms = 60_000; second_prompt_ms = 2_000 }
let party_size = 6

let party =
  List.init party_size (fun i : L.member ->
      { slot = i + 1; species = ""; nickname = None })

let policy = P.for_everyone { P.decline_all with evolve = true }

(* B held for most of each second while a cancelled scene's backdrop shows. *)
let cancel_press : Input.press_timing = { hold = 800; release = 200 }

(* What the steps read and press in the game. *)
type game_steps = {
  read_screen : unit -> screen;
  submit : Input.submit;
  now : unit -> float;
}

let prompt s = s.yes_no && s.dialog <> Sv_readers.Dialog_box.No_dialog

(* A Yes/No that follows no scene or other Yes/No is first told as the next
   member's EXP ([Exp None]): Level_up gives a question to the member whose
   screens came before it, and SV's EXP lines were in the battle. *)
let look ~(last : L.look) s : L.look =
  match last with
  | _ when not (prompt s) ->
      if s.scene <> Scene.Not_shown then Evolving None else Back
  | Evolving _ | Move_prompt | Exp _ -> Move_prompt
  | Stats _ | Forget_list | Back | Timed_out -> Exp None

(* [last]: what [next] last reported. *)
let next r last () =
  let l = look ~last:!last (r.read_screen ()) in
  last := l;
  l

let elapsed r since ms = r.now () -. since >= float_of_int ms

(* The scene played through: A every second (B for a cancel while the
   backdrop before the evolution shows), until a Yes/No ([Continues]) or no
   scene for [ended_ms] ([Ended]). *)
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

(* No (B); once that Yes/No has gone, Yes (A) to a second one ("give up on
   learning?") if it shows within [second_prompt_ms]. *)
let decline r () =
  Input.press r.submit Wire.B;
  match wait_for r ~timeout_ms:timing.look_ms (fun s -> not (prompt s)) with
  | None -> false
  | Some _ ->
      (match wait_for r ~timeout_ms:timing.second_prompt_ms prompt with
      | Some _ -> Input.press r.submit Wire.A
      | None -> ());
      true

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
    leave_list = unsupported log "leaving the list to forget from";
    decline = decline r;
    evolution = evolution r;
    log;
  }
