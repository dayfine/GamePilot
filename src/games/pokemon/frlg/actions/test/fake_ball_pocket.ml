(* A battle bag's Poke Balls pocket in a list: its rows' names, the cursor, and
   what was thrown. Each ball thrown leaves its row, as a stack of one does. *)

open Frlg_actions

type t = {
  mutable rows : string list;
  mutable cursor : int;
  mutable unread_finds : int;
  mutable unread_names : int;
  mutable thrown : string list;
  mutable is_open : bool;
}

let make ?(unread_finds = 0) ?(unread_names = 0) rows =
  { rows; cursor = 0; unread_finds; unread_names; thrown = []; is_open = false }

let thrown t = List.rev t.thrown
let shown t () = List.nth_opt (t.rows @ [ "CANCEL" ]) t.cursor

let read_cursor t () =
  if t.unread_names > 0 then (
    t.unread_names <- t.unread_names - 1;
    None)
  else shown t ()

let find t slug =
  let is_it name = Option.is_some (Bag_items.display_name [ name ] slug) in
  if t.unread_finds > 0 then (
    t.unread_finds <- t.unread_finds - 1;
    false)
  else
    match List.find_index is_it t.rows with
    | Some row ->
        t.cursor <- row;
        true
    | None -> false

let throw t () =
  let name = List.nth t.rows t.cursor in
  t.thrown <- name :: t.thrown;
  t.rows <- List.filteri (fun row _ -> row <> t.cursor) t.rows;
  t.is_open <- false

let game_steps t : Battle_ball.game_steps =
  {
    open_balls =
      (fun () ->
        t.is_open <- true;
        t.cursor <- 0);
    move_to_ball = find t;
    move_to_top = (fun () -> t.cursor <- 0);
    move_down = (fun rows -> t.cursor <- t.cursor + rows);
    read_cursor = read_cursor t;
    close_bag = (fun () -> t.is_open <- false);
    throw_at_cursor = throw t;
  }
