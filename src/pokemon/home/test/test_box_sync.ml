(* Unit tests for Pokemon_home.Box_sync: ring-distance math, config validation,
   full deposit -> save -> reopen -> return -> save -> close round-trip, and
   refusal to overwrite a non-empty game box. *)

module S = Pokemon_home.Box_sync
module B = Pokemon_home.Box_view

(* In-memory stand-in for Pokémon HOME's 300 boxes, a connected game's 32
   boxes, cursor pane/position, held 6x5 block, and save/reopen/close counts. *)
type state = {
  home : string option array;
  game : string option array;
  mutable home_box : int;
  mutable game_box : int;
  mutable pane : B.pane;
  mutable holding : string option;
  mutable multi_select : bool;
  mutable saves : int;
  mutable reopens : int;
  mutable closed : bool;
  mutable snapshot_after_save1 :
    (string option array * string option array) option;
}

let make_state () =
  let home = Array.make 300 None in
  for b = 241 to 250 do
    home.(b - 1) <- Some (Printf.sprintf "box-%d" b)
  done;
  {
    home;
    game = Array.make 32 None;
    home_box = 1;
    game_box = 1;
    pane = Home_box;
    holding = None;
    multi_select = false;
    saves = 0;
    reopens = 0;
    closed = false;
    snapshot_after_save1 = None;
  }

let wrap n total =
  let r = (n - 1) mod total in
  (if r < 0 then r + total else r) + 1

let active_contents st = function
  | B.Home_box -> st.home.(st.home_box - 1)
  | B.Game_box -> st.game.(st.game_box - 1)

let set_contents st pane v =
  match pane with
  | B.Home_box -> st.home.(st.home_box - 1) <- v
  | B.Game_box -> st.game.(st.game_box - 1) <- v

(* Fake Box_sync.game_steps backed by [state], standing in for the live Switch
   daemon and Pokémon HOME screen readers so run_sync can be exercised
   deterministically without hardware. *)
let fake_game_steps st : S.game_steps =
  {
    ensure_multi_select =
      (fun () ->
        st.multi_select <- true;
        Ok ());
    goto_home_box =
      (fun target ->
        st.home_box <- target;
        Ok ());
    expect_home_box =
      (fun target ->
        if st.home_box = target then Ok ()
        else Error (Printf.sprintf "expected HOME %d got %d" target st.home_box));
    expect_pane_empty =
      (fun pane msg ->
        if active_contents st pane = None then Ok () else Error msg);
    expect_pane_occupied =
      (fun pane msg ->
        if active_contents st pane <> None then Ok () else Error msg);
    move_cursor_right_pane = (fun () -> st.pane <- Game_box);
    move_cursor_left_pane = (fun () -> st.pane <- Home_box);
    shift_box =
      (fun dir n ->
        let step = match dir with Prev_box -> -n | Next_box -> n in
        match st.pane with
        | Home_box -> st.home_box <- wrap (st.home_box + step) 300
        | Game_box -> st.game_box <- wrap (st.game_box + step) 32);
    pickup_full_box =
      (fun () ->
        assert (st.holding = None);
        st.holding <- active_contents st st.pane;
        set_contents st st.pane None);
    drop_box =
      (fun () ->
        assert (st.holding <> None);
        assert (active_contents st st.pane = None);
        set_contents st st.pane st.holding;
        st.holding <- None);
    save =
      (fun () ->
        st.saves <- st.saves + 1;
        if st.saves = 1 then
          st.snapshot_after_save1 <-
            Some (Array.copy st.home, Array.copy st.game);
        Ok ());
    reopen_game =
      (fun () ->
        st.reopens <- st.reopens + 1;
        st.game_box <- 1;
        st.pane <- Home_box;
        Ok ());
    close =
      (fun () ->
        st.closed <- true;
        Ok ());
    log = ignore;
  }

let test_shortest_delta () =
  assert (S.shortest_delta ~current:1 ~target:241 = -60);
  assert (S.shortest_delta ~current:241 ~target:1 = 60);
  assert (S.shortest_delta ~current:241 ~target:250 = 9);
  assert (S.shortest_delta ~current:250 ~target:241 = -9);
  assert (S.shortest_delta ~current:150 ~target:150 = 0)

let test_validate_config () =
  assert (
    S.validate_config { home_start = 241; box_count = 10; game_boxes = 32 }
    = Ok ());
  assert (
    Result.is_error
      (S.validate_config { home_start = 0; box_count = 10; game_boxes = 32 }));
  assert (
    Result.is_error
      (S.validate_config { home_start = 295; box_count = 10; game_boxes = 32 }));
  assert (
    Result.is_error
      (S.validate_config { home_start = 1; box_count = 33; game_boxes = 32 }))

let test_full_sync () =
  let st = make_state () in
  let cfg : S.config = { home_start = 241; box_count = 10; game_boxes = 32 } in
  (match S.run_sync (fake_game_steps st) cfg with
  | Ok () -> ()
  | Error e -> failwith ("expected Ok, got Error: " ^ e));
  assert st.multi_select;
  assert (st.saves = 2);
  assert (st.reopens = 1);
  assert st.closed;
  assert (st.holding = None);
  let home_mid, game_mid = Option.get st.snapshot_after_save1 in
  for i = 0 to 9 do
    assert (home_mid.(241 + i - 1) = None);
    assert (game_mid.(32 - i - 1) = Some (Printf.sprintf "box-%d" (241 + i)))
  done;
  for i = 0 to 9 do
    assert (st.home.(241 + i - 1) = Some (Printf.sprintf "box-%d" (241 + i)));
    assert (st.game.(32 - i - 1) = None)
  done

let test_refuses_non_empty_game_box () =
  let st = make_state () in
  st.game.(30 - 1) <- Some "existing-pokemon";
  let cfg : S.config = { home_start = 241; box_count = 10; game_boxes = 32 } in
  (match S.run_sync (fake_game_steps st) cfg with
  | Error _ -> ()
  | Ok () -> failwith "expected Error when target game box is occupied");
  assert (st.saves = 0);
  assert (not st.closed);
  assert (st.game.(30 - 1) = Some "existing-pokemon")

let () =
  test_shortest_delta ();
  test_validate_config ();
  test_full_sync ();
  test_refuses_non_empty_game_box ()
