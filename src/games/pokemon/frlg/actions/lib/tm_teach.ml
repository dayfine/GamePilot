(* As the fork's lab teach step (PokemonFRLG_AutoStoryTeach on
   frlg/check-levels, not in gamepilot/base): moves read first, all decided
   before the bag opens, moves read again after. GamePilot's screens differ:
   the party menu's prompts and the list to forget from are the Rare Candy's
   (pokefirered party_menu.c [ItemUseCB_TMHM] asks as [MonTryLearningNewMove]
   does), and the TM case is read by its rows' text (Tm_case). *)

module Level_up = Pokemon_battle.Level_up
module F = Pokemon_engine.Failure
module J = Json_field

let ( let* ) = Result.bind

type teach = {
  item : string;
  member : Action_args.member;
  replacing : string option;
}

type moves = { tm_names : string list; move_names : (string * string) list }

let tm_count = 50
let hm_count = 8
let known_max = 4

(* "tm01".."tm50", "hm01".."hm08": the TM case's item order. *)
let item_index item =
  let number prefix count =
    match int_of_string_opt (String.sub item 2 2) with
    | Some n when String.sub item 0 2 = prefix && n >= 1 && n <= count ->
        Some (n - 1)
    | _ -> None
  in
  if String.length item <> 4 then None
  else
    match number "tm" tm_count with
    | Some i -> Some i
    | None -> Option.map (( + ) tm_count) (number "hm" hm_count)

let slug_of moves name =
  Option.map fst (List.find_opt (fun (_, n) -> n = name) moves.move_names)

let item_move moves item =
  Option.bind (item_index item) (fun i ->
      Option.bind (List.nth_opt moves.tm_names i) (fun name ->
          Option.map (fun slug -> (slug, name)) (slug_of moves name)))

let hm_moves moves =
  List.filter_map (slug_of moves)
    (List.filteri (fun i _ -> i >= tm_count) moves.tm_names)

let read_teach ~options ~where args =
  let* replacing = J.string_opt ~where "replacing" args in
  let* member = Action_args.member ~options ~where args in
  let* item = J.string ~where "item" args in
  if Option.is_none (item_index item) then
    J.error "%sitem is %s, not a TM or HM (tm01-tm50, hm01-hm08)." where item
  else Ok { item; member; replacing }

let decode ?(options = Run_options.none) args =
  Action_args.decode ~action:"teach_move" (read_teach ~options) args

let describe t =
  Printf.sprintf "%s to %s%s" t.item
    (Action_args.member_to_string t.member)
    (Option.fold ~none:"" ~some:(( ^ ) ", forgetting ") t.replacing)

type game_steps = {
  read_moves : slot:int -> (string list, F.cause) result;
  open_item : item:string -> (bool, F.cause) result;
  choose_member : slot:int -> (unit, F.cause) result;
  level_up : Level_up.game_steps;
  through_scene : unit -> (unit, F.cause) result;
  close_case : unit -> (unit, F.cause) result;
  log : string -> unit;
}

type decision = Already_known | Learn_free | Forget of string
type outcome = Known | Learned

let decide ~hm_moves ~known ~move replacing =
  let full = List.length known >= known_max in
  match replacing with
  | _ when List.mem move known -> Ok Already_known
  | _ when not full -> Ok Learn_free
  | None -> Error "it knows four moves and the plan names none to replace"
  | Some r when List.mem r hm_moves ->
      Error (r ^ " is an HM move: the game will not forget it")
  | Some r when not (List.mem r known) -> Error (r ^ " is not among its moves")
  | Some r -> Ok (Forget r)

let failed why = Error (F.cause "teach_failed" why)

(* Off the list: B, then YES to "Stop trying to teach ...?". *)
let leave steps why =
  ignore (steps.level_up.leave_list () : bool);
  failed why

let row_of move known = List.find_index (fun m -> m = Some move) known

let on_list steps ~move replacing =
  let l = steps.level_up.read_list () in
  match (l.offered, row_of replacing l.known) with
  | Some offered, _ when offered <> move ->
      leave steps ("the list offers " ^ offered ^ ", not " ^ move)
  | None, _ -> leave steps "the move offered did not read"
  | _, None -> leave steps (replacing ^ " does not read on the list")
  | Some _, Some row ->
      if steps.level_up.forget row then steps.through_scene ()
      else failed (Printf.sprintf "move %d was not forgotten" row)

let on_prompt steps ~move = function
  | Forget replacing when steps.level_up.open_list () ->
      on_list steps ~move replacing
  | Forget _ -> failed "the list to forget from did not show"
  | Learn_free | Already_known ->
      ignore (steps.level_up.decline () : bool);
      failed "asked for a move to forget with a free slot"

(* After A on the member: the question to forget a move, or the TM's scene
   (its pages may not read as the party's: A through it), or the case back
   (a free slot's scene ran through, or the game refused). *)
let answer steps ~move decision =
  match steps.level_up.next () with
  | Back -> Ok ()
  | Move_prompt -> on_prompt steps ~move decision
  | Forget_list -> (
      match decision with
      | Forget replacing -> on_list steps ~move replacing
      | Learn_free | Already_known -> leave steps "a list with a free slot")
  | Timed_out | Evolving _ -> steps.through_scene ()
  | Exp _ | Stats _ -> failed "a level-up screen after the TM"

let verified ~slot ~move decision after =
  let learned = List.mem move after in
  match decision with
  | Forget r when learned && not (List.mem r after) -> Ok Learned
  | Learn_free when learned -> Ok Learned
  | _ ->
      let knows = String.concat ", " after in
      Error
        (F.cause "not_learned"
           (Printf.sprintf "slot %d knows %s, not %s" slot knows move))

let teach steps ~slot ~item ~move decision =
  let* opened = steps.open_item ~item in
  if not opened then
    Error (F.cause "not_in_case" (item ^ ": not in the TM case"))
  else
    let* () = steps.choose_member ~slot in
    let* () = answer steps ~move decision in
    let* () = steps.close_case () in
    let* after = steps.read_moves ~slot in
    verified ~slot ~move decision after

let run steps ~hm_moves ~slot ~item ~move replacing =
  let* known = steps.read_moves ~slot in
  match decide ~hm_moves ~known ~move replacing with
  | Error why -> Error (F.cause ~repeats:true "teach_refused" why)
  | Ok Already_known ->
      steps.log (Printf.sprintf "Teach: slot %d already knows %s." slot move);
      Ok Known
  | Ok decision ->
      steps.log
        (Printf.sprintf "Teach: %s to slot %d (%s)." move slot
           (String.concat ", " known));
      teach steps ~slot ~item ~move decision
