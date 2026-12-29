module Screen = Octopath0_readers.Battle_screen
module Cursor = Octopath0_readers.Battle_cursor
module Member = Octopath0_readers.Party_member

type game_steps = Screen.t Game_screen.game_steps
type target = Marked_target | Ally of Member.place
type boost = No_boost | As_far_as_it_goes | Only_at_max

type skill = {
  name : string;
  list : Cursor.command;
  row : int;
  boost : boost;
  target : target;
}

type use = Used | Not_usable of string

let ( let* ) = Result.bind

type timing = {
  list_ms : int;  (** a list or a target opening *)
  move_ms : int;  (** the hand moving a row *)
  settle_ms : int;  (** between the two reads of a row *)
  target_ms : int;  (** a target's marks settling *)
}

let timing =
  { list_ms = 2500; move_ms = 1000; settle_ms = 120; target_ms = 500 }

let most_moves = 14
let most_backs = 4
let max_boosts = 3

let list_open (s : Screen.t) =
  s.cursor <> None
  &&
  match s.panel with
  | Some { acting_row = Some _; _ } -> true
  | Some _ | None -> false

let await (steps : game_steps) ~timeout_ms holds = steps.await ~timeout_ms holds

(* Presses toward [target] a row at a time until [row_of] reads it twice. *)
let rec move_to (steps : game_steps) ~moves ~row_of target =
  match await steps ~timeout_ms:timing.list_ms (fun s -> row_of s <> None) with
  | None -> Error "the hand is on no row"
  | Some _ when moves = 0 ->
      Error (Printf.sprintf "the hand did not reach row %d" (target + 1))
  | Some s when row_of s = Some target ->
      steps.wait timing.settle_ms;
      let still = Option.bind (Game_screen.now steps) row_of in
      if still = Some target then Ok ()
      else move_to steps ~moves:(moves - 1) ~row_of target
  | Some s ->
      let here = row_of s in
      steps.press (if here < Some target then Wire.Down else Up);
      let moved s = row_of s <> None && row_of s <> here in
      ignore (await steps ~timeout_ms:timing.move_ms moved : Screen.t option);
      move_to steps ~moves:(moves - 1) ~row_of target

let command_row (s : Screen.t) =
  match s.cursor with Some (Commands r) -> Some r | _ -> None

let skill_row (s : Screen.t) =
  match s.cursor with Some (Skills r) -> Some r | _ -> None

let rec to_commands (steps : game_steps) ~backs =
  let on_list (s : Screen.t) = s.cursor <> None in
  match await steps ~timeout_ms:timing.list_ms on_list with
  | Some { cursor = Some (Commands _); _ } -> Ok ()
  | (Some _ | None) when backs = 0 -> Error "the command list does not open"
  | Some _ | None ->
      steps.press Wire.B;
      ignore
        (await steps ~timeout_ms:timing.move_ms (fun s -> command_row s <> None)
          : Screen.t option);
      to_commands steps ~backs:(backs - 1)

let choose (steps : game_steps) command =
  let* () = to_commands steps ~backs:most_backs in
  let row = Cursor.row_of_command command in
  let* () = move_to steps ~moves:most_moves ~row_of:command_row row in
  steps.press Wire.A;
  Ok ()

let bring_reserve (steps : game_steps) =
  let* () = to_commands steps ~backs:most_backs in
  steps.press Wire.ZR;
  Ok ()

let open_skills (steps : game_steps) list =
  let* () = choose steps list in
  let opened s = skill_row s <> None in
  match await steps ~timeout_ms:timing.list_ms opened with
  | Some _ -> Ok ()
  | None -> Error "the skill list does not open"

let press_times (steps : game_steps) button n =
  for _ = 1 to n do
    steps.press button
  done

let boost_reads_full (steps : game_steps) =
  let full (s : Screen.t) = s.words.boost = Some Full in
  await steps ~timeout_ms:timing.list_ms full <> None

(* Whether the skill may go on with the boost it got. *)
let boosted (steps : game_steps) = function
  | No_boost -> true
  | As_far_as_it_goes ->
      press_times steps Wire.R max_boosts;
      true
  | Only_at_max ->
      press_times steps Wire.R max_boosts;
      let full = boost_reads_full steps in
      if not full then press_times steps Wire.L max_boosts;
      full

let ally_row (place : Member.place) (s : Screen.t) =
  match s.ally with
  | Some at when at.side = place.side -> Some at.row
  | Some _ | None -> None

let pick_target (steps : game_steps) = function
  | Marked_target ->
      steps.wait timing.target_ms;
      Ok ()
  | Ally place ->
      move_to steps ~moves:most_moves ~row_of:(ally_row place) place.row

let confirm (steps : game_steps) skill =
  steps.press Wire.A;
  let targeting (s : Screen.t) = s.cursor = None in
  match await steps ~timeout_ms:timing.list_ms targeting with
  | None -> Ok (Not_usable "the game refused it")
  | Some _ ->
      let* () = pick_target steps skill.target in
      steps.press Wire.A;
      Ok Used

let use_skill (steps : game_steps) skill =
  let* () = open_skills steps skill.list in
  let* () = move_to steps ~moves:most_moves ~row_of:skill_row skill.row in
  if boosted steps skill.boost then confirm steps skill
  else Ok (Not_usable "its boost does not reach MAX")
