(* Move_pokemon: fake_game_steps tests for box-title scrolling across the 14->1
   wrap, MOVE/PLACE menu verification, SHIFT refusal on an occupied target,
   and Box 3 hand routing avoiding position 0 (0x0351). *)

open OUnit2
open Matchers
open Frlg_actions
module M = Move_pokemon
module P = Living_dex_plan

type fake_state = {
  mutable cur_box : int;
  mutable on_title : bool;
  mutable row : int;
  mutable col : int;
  mutable holding : string option;
  mutable menu_open : bool;
  mutable visited_box3_pos0 : bool;
  mutable closed : bool;
  board : (int * int, string) Hashtbl.t;
}

let make_fake ~start_box initial =
  let board = Hashtbl.create 32 in
  List.iter (fun (b, p, sp) -> Hashtbl.replace board (b, p) sp) initial;
  let st =
    {
      cur_box = start_box;
      on_title = false;
      row = 0;
      col = 0;
      holding = None;
      menu_open = false;
      visited_box3_pos0 = false;
      closed = false;
      board;
    }
  in
  let pos () = (st.row * 6) + st.col in
  let check_ace () =
    if (not st.on_title) && st.cur_box = 3 && pos () = 0 then
      st.visited_box3_pos0 <- true
  in
  let press = function
    | Wire.Up ->
        if st.on_title then ()
        else if st.row = 0 then st.on_title <- true
        else (
          st.row <- st.row - 1;
          check_ace ())
    | Wire.Down ->
        if st.on_title then (
          st.on_title <- false;
          st.row <- 0;
          st.col <- 2)
        else if st.row < 4 then st.row <- st.row + 1;
        check_ace ()
    | Wire.Left ->
        if st.on_title then
          st.cur_box <- (if st.cur_box = 1 then 14 else st.cur_box - 1)
        else (
          st.col <- (if st.col = 0 then 5 else st.col - 1);
          check_ace ())
    | Wire.Right ->
        if st.on_title then
          st.cur_box <- (if st.cur_box = 14 then 1 else st.cur_box + 1)
        else (
          st.col <- (if st.col = 5 then 0 else st.col + 1);
          check_ace ())
    | Wire.A ->
        if not st.menu_open then st.menu_open <- true
        else (
          st.menu_open <- false;
          match st.holding with
          | None ->
              st.holding <- Hashtbl.find_opt st.board (st.cur_box, pos ());
              Hashtbl.remove st.board (st.cur_box, pos ())
          | Some sp ->
              Hashtbl.replace st.board (st.cur_box, pos ()) sp;
              st.holding <- None)
    | Wire.B -> st.menu_open <- false
    | _ -> ()
  in
  let read_menu_row0 () =
    if not st.menu_open then None
    else
      let occ = Hashtbl.mem st.board (st.cur_box, pos ()) in
      match (st.holding, occ) with
      | None, true -> Some "MOVE"
      | Some _, false -> Some "PLACE"
      | Some _, true -> Some "SHIFT"
      | None, false -> Some "CANCEL"
  in
  let steps : M.game_steps =
    {
      open_move_pokemon = (fun () -> ());
      press;
      is_stars = (fun () -> st.on_title && st.cur_box = 1);
      read_species = (fun () -> Hashtbl.find_opt st.board (st.cur_box, pos ()));
      read_menu_row0;
      close = (fun () -> st.closed <- true);
    }
  in
  (st, steps)

let run_checked ~steps ?intake_box moves =
  M.run ~log:(fun _ -> ()) steps ?intake_box moves

let show_str_opt = function
  | None -> "None"
  | Some s -> Printf.sprintf "Some %S" s

let cases =
  [
    ( "moves across 14->1 wrap and leaves PC on intake_box 4" >:: fun _ ->
      let st, steps =
        make_fake ~start_box:13 [ (14, 0, "lapras"); (3, 6, "rattata") ]
      in
      let moves : P.move list =
        [
          {
            from = { box = 14; pos = 0 };
            to_ = { box = 1; pos = 5 };
            species = "lapras";
          };
          {
            from = { box = 3; pos = 6 };
            to_ = { box = 1; pos = 6 };
            species = "rattata";
          };
        ]
      in
      match run_checked ~steps ~intake_box:4 moves with
      | Error e -> assert_failure (Pokemon_engine.Failure.cause_to_string e)
      | Ok () ->
          assert_that
            (Hashtbl.find_opt st.board (1, 5))
            (equal_to ~printer:show_str_opt (Some "lapras"));
          assert_that
            (Hashtbl.find_opt st.board (1, 6))
            (equal_to ~printer:show_str_opt (Some "rattata"));
          assert_that
            (Hashtbl.mem st.board (14, 0))
            (equal_to ~printer:string_of_bool false);
          assert_that st.cur_box (equal_to ~printer:string_of_int 4);
          assert_that st.visited_box3_pos0
            (equal_to ~printer:string_of_bool false);
          assert_that st.closed (equal_to ~printer:string_of_bool true) );
    ( "refuses occupied target slot (SHIFT)" >:: fun _ ->
      let _, steps =
        make_fake ~start_box:1 [ (1, 0, "lapras"); (8, 0, "bulbasaur") ]
      in
      let mv : P.move =
        {
          from = { box = 1; pos = 0 };
          to_ = { box = 8; pos = 0 };
          species = "lapras";
        }
      in
      match run_checked ~steps [ mv ] with
      | Error f ->
          assert_that f.code (equal_to ~printer:Fun.id "move_slot_occupied")
      | Ok () -> assert_failure "expected move_slot_occupied" );
    ( "refuses species mismatch before grabbing" >:: fun _ ->
      let _, steps = make_fake ~start_box:1 [ (1, 0, "ekans") ] in
      let mv : P.move =
        {
          from = { box = 1; pos = 0 };
          to_ = { box = 8; pos = 0 };
          species = "lapras";
        }
      in
      match run_checked ~steps [ mv ] with
      | Error f ->
          assert_that f.code (equal_to ~printer:Fun.id "move_species_mismatch")
      | Ok () -> assert_failure "expected move_species_mismatch" );
  ]

let () = run_test_tt_main ("move pokemon" >::: cases)
