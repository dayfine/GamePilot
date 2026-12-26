module F = Pokemon_engine.Failure

type request = { slot : int; move : string; forget : string }
type list_line = Move of string | Cancel | Unread

type game_steps = {
  known_moves : unit -> string list option;
  open_list : unit -> unit;
  line_at_arrow : unit -> list_line;
  arrow_down : unit -> unit;
  choose_line : unit -> unit;
  forget_row : int -> unit;
}

let max_lines = 25
let full_move_set = 4
let ( let* ) = Result.bind
let failure code fmt = Printf.ksprintf (fun d -> Error (F.cause code d)) fmt
let listed moves = String.concat ", " moves

let read_known steps req =
  match steps.known_moves () with
  | Some known -> Ok known
  | None ->
      failure "no_summary" "slot %d's moves did not read on its summary"
        req.slot

let row_to_forget req known =
  match List.find_index (String.equal req.forget) known with
  | None ->
      failure "relearn_refused" "slot %d does not know %s (it knows %s)"
        req.slot req.forget (listed known)
  | Some _ when List.length known < full_move_set ->
      failure "relearn_refused" "slot %d has a free move slot (it knows %s)"
        req.slot (listed known)
  | Some row -> Ok row

let rec find_line steps move seen =
  if List.length seen >= max_lines then
    failure "not_in_list" "%s is not in the first %d lines" move max_lines
  else
    match steps.line_at_arrow () with
    | Move m when m = move -> Ok ()
    | Move m ->
        steps.arrow_down ();
        find_line steps move (m :: seen)
    | Cancel ->
        failure "not_in_list" "the list has no %s (it has %s)" move
          (listed (List.rev seen))
    | Unread ->
        failure "list_unread" "no move read at the arrow, after %s"
          (listed (List.rev seen))

let check_known req known =
  if List.mem req.move known && not (List.mem req.forget known) then Ok ()
  else
    failure "not_relearned" "slot %d knows %s, wanted %s in place of %s"
      req.slot (listed known) req.move req.forget

let replace_move steps ~log req known =
  let* row = row_to_forget req known in
  steps.open_list ();
  let* () = find_line steps req.move [] in
  log (Printf.sprintf "Relearn: %s found in his list." req.move);
  steps.choose_line ();
  steps.forget_row row;
  let* now_known = read_known steps req in
  check_known req now_known

let relearn steps ~log req =
  let* known = read_known steps req in
  if List.mem req.move known then (
    log
      (Printf.sprintf "Relearn: slot %d already knows %s; skipped." req.slot
         req.move);
    Ok ())
  else replace_move steps ~log req known
