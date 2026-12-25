(* Ace_code on a fake box screen: 14 boxes of 30 slots with their titles
   and wallpapers (a new game's unless [walls] says otherwise; [None] reads as
   none of the four; the first [no_screen] reads show no box screen), the
   hand on the title or a slot, a box's grid read only with the hand on its
   title (each read noted; [grid_unread] reads as nothing), RIGHT on the title to
   the next box, and a rename that sets the shown box's title. Run against the
   real preset table. *)

open Frlg_actions
module C = Ace_code
module W = Frlg_readers.Pc_box_screen

let table = Result.get_ok (Ace_presets.load ())
let master = Option.get (Ace_presets.find table "master-ball")
let luxury = Option.get (Ace_presets.find table "luxury-ball")
let ace = "0x0351"

type fake = {
  slots : string option array array;
  titles : string array;
  walls : W.wallpaper option array;
  stars_boxes : int list;  (** 1-based box numbers whose bar reads as Stars *)
  mutable box : int;
  mutable at : Box_hand.spot;  (** where the hand is ({!Box_hand.step}) *)
  mutable typed : string list;
  unread : int option;  (** a box (0-based) whose title reads as nothing *)
  mutable drops : int;  (** RIGHT presses on the title still to drop *)
  drop_after_rename : int;  (** RIGHT presses dropped after each rename *)
  mutable no_screen : int;  (** wallpaper reads still to see no box screen *)
  grid_unread : int option;  (** a box (1-based) whose grid reads as nothing *)
  mutable grids : int list;  (** the boxes (1-based) whose grid was read *)
}

let press f (b : Wire.button) =
  match (f.at, b) with
  | Title, Right when f.drops > 0 -> f.drops <- f.drops - 1
  | Title, Right -> f.box <- (f.box + 1) mod 14
  | Title, Left -> f.box <- (f.box + 13) mod 14
  | at, b -> Option.iter (fun s -> f.at <- s) (Box_hand.step at b)

let held f = match f.at with Slot s -> f.slots.(f.box).(s) | _ -> None

let read_grid f () =
  match f.at with
  | Title when Some (f.box + 1) <> f.grid_unread ->
      f.grids <- (f.box + 1) :: f.grids;
      Some (Array.to_list (Array.map Option.is_some f.slots.(f.box)))
  | _ -> None

let steps f : C.game_steps =
  {
    open_move_pokemon = (fun () -> f.at <- Slot 0);
    press = press f;
    read_title =
      (fun cs ->
        let t = f.titles.(f.box) in
        if Some f.box <> f.unread && List.mem t cs then Some t else None);
    read_wallpaper =
      (fun () ->
        if f.no_screen > 0 then (
          f.no_screen <- f.no_screen - 1;
          C.No_box_screen)
        else if List.mem (f.box + 1) f.stars_boxes then C.Stars
        else C.Shows f.walls.(f.box));
    read_grid = read_grid f;
    ace_at_hand = (fun () -> held f = Some ace);
    name_title =
      (fun ~others:_ name ->
        f.typed <- Printf.sprintf "%d:%s" (f.box + 1) name :: f.typed;
        f.titles.(f.box) <- name;
        f.drops <- f.drop_after_rename);
    close = (fun () -> ());
  }

let new_game i = Some (W.default_wallpaper (i + 1))

let make ?(box = 2) ?(titles = fun i -> Printf.sprintf "BOX%d" (i + 1))
    ?(walls = new_game) ?(stars_boxes = []) ?(stray = None) ?unread
    ?(drop_after_rename = 0) ?(no_screen = 0) ?grid_unread () =
  let slots = Array.init 14 (fun _ -> Array.make 30 None) in
  slots.(2).(0) <- Some ace;
  slots.(2).(1) <- Some "MAGIKARP";
  slots.(0).(0) <- Some "MIMIEN";
  Option.iter (fun (b, s) -> slots.(b - 1).(s - 1) <- Some "stray") stray;
  {
    slots;
    titles = Array.init 14 titles;
    walls = Array.init 14 walls;
    stars_boxes;
    box;
    at = Slot 0;
    typed = [];
    unread;
    drops = 0;
    drop_after_rename;
    no_screen;
    grid_unread;
    grids = [];
  }

let outcome f run =
  match run (steps f) with
  | () -> "ok"
  | exception Menu_input.Action_failed c -> c.code ^ ": " ^ c.detail

let check f =
  let o = outcome f (fun s -> C.check_boxes s ~log:ignore table) in
  Printf.sprintf "%s; grids read: %s" o
    (String.concat " " (List.rev_map string_of_int f.grids))

let enter item f =
  let o = outcome f (fun s -> C.enter_code s ~log:ignore table item) in
  Printf.sprintf "%s; typed %d: %s" o (List.length f.typed)
    (String.concat ", " (List.rev f.typed))

(* The check of an entered code: [partner] in Box 3 slot 2. *)
let recheck ?(partner = true) ?(ace_there = true) item f =
  if not partner then f.slots.(2).(1) <- None;
  if not ace_there then f.slots.(2).(0) <- None;
  let o = outcome f (fun s -> C.check_code s ~log:ignore table item) in
  Printf.sprintf "%s; typed %d" o (List.length f.typed)

let named item i = Ace_presets.box_name item (i + 1)
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "ace_code"
    [
      case "the boxes as ace_setup leaves them: one grid read a box"
        (fun () -> check (make ()))
        "ok; grids read: 3 13 14";
      case "a Pokémon in Box 13 slot 9"
        (fun () -> check (make ~stray:(Some (13, 9)) ()))
        "ace_box_not_empty: Box 13 slot 9 holds a Pokémon; grids read: 3 13";
      case "Box 13 slot 6 may hold one"
        (fun () -> check (make ~stray:(Some (13, 6)) ()))
        "ok; grids read: 3 13 14";
      case "a Pokémon in Box 14 slot 30"
        (fun () -> check (make ~stray:(Some (14, 30)) ()))
        "ace_box_not_empty: Box 14 slot 30 holds a Pokémon; grids read: 3 13 14";
      case "Box 14's grid does not read"
        (fun () -> check (make ~grid_unread:14 ()))
        "ace_box_not_empty: Box 14's slots do not read; grids read: 3 13";
      case "no 0x0351 in Box 3 slot 1"
        (fun () ->
          let f = make () in
          f.slots.(2).(0) <- None;
          check f)
        "ace_not_in_slot: Box 3 slot 1 does not show species 0x0351; grids \
         read: 3";
      case "no partner in Box 3 slot 2: stopped before a name is typed"
        (fun () ->
          let f = make () in
          f.slots.(2).(1) <- None;
          check f)
        "ace_partner_missing: Box 3 slot 2 shows no partner; grids read: 3";
      case "default names: all 14 typed, from Box 1"
        (fun () -> enter master (make ~box:7 ()))
        "ok; typed 14: 1:xFUnDRRn, 2:……o/E!n, 3:EE …l‘, 4:E♀BRm, 5:G……o, \
         6:EEEJD!n, 7:EEIB!n, 8:EI/!n, 9:'BRm, 10: FoHIoor, 11:xn, 12:A, 13:A, \
         14:A";
      case "Master Ball's code, then Luxury Ball's: only Box 5 retyped"
        (fun () -> enter luxury (make ~titles:(named master) ()))
        "ok; typed 1: 5:Q……o";
      case "the same item again: nothing typed"
        (fun () -> enter master (make ~titles:(named master) ()))
        "ok; typed 0: ";
      case "a title that reads no name is retyped"
        (fun () -> enter master (make ~titles:(named master) ~unread:5 ()))
        "ok; typed 1: 6:EEEJD!n";
      case "a box named as another box: stopped, not renamed"
        (fun () ->
          let titles i = if i = 5 then "BOX7" else named master i in
          enter master (make ~titles ()))
        "ace_box_lost: Box 6's title reads \"BOX7\", another box's name; typed \
         0: ";
      case "a RIGHT dropped after each rename: pressed again"
        (fun () ->
          let f = make ~titles:(named luxury) ~drop_after_rename:1 () in
          f.titles.(3) <- "BOX4";
          let o = enter master f in
          o ^ "; Box 6 " ^ f.titles.(5))
        "ok; typed 2: 4:E♀BRm, 5:G……o; Box 6 EEEJD!n";
      case "four RIGHTs dropped: stopped"
        (fun () ->
          enter master (make ~titles:(named luxury) ~drop_after_rename:4 ()))
        "ace_box_lost: RIGHT did not reach Box 6; typed 1: 5:G……o";
      case "Box 13 left BOX13, the rest right: renamed, the wrap reaches Box 1"
        (fun () ->
          let titles i = if i = 12 then "BOX13" else named master i in
          enter master (make ~titles ()))
        "ok; typed 1: 13:A";
      case "Box 6's wallpaper changed by hand: stopped before Box 13 is read"
        (fun () ->
          check
            (make
               ~walls:(fun i -> if i = 5 then Some W.Desert else new_game i)
               ()))
        "ace_box_wallpaper: Box 6 shows the Desert wallpaper, not its default \
         City: set it back to City (WALLPAPER on the box title's menu) before \
         the code is entered; grids read: 3";
      case "Box 1's wallpaper none of the four: stopped at once"
        (fun () ->
          enter master
            (make ~walls:(fun i -> if i = 0 then None else new_game i) ()))
        "ace_box_wallpaper: Box 1 shows none of the new game's wallpapers \
         (Forest, City, Desert, Savanna), not its default Forest: set it back \
         to Forest (WALLPAPER on the box title's menu) before the code is \
         entered; typed 0: ";
      case "Box 1's box screen missed once: read again, the check goes on"
        (fun () -> check (make ~no_screen:1 ()))
        "ok; grids read: 3 13 14";
      case "Box 1's box screen missed twice: unread, not a wallpaper to fix"
        (fun () -> enter master (make ~no_screen:2 ()))
        "ace_box_unread: Box 1's wallpaper was not read: the box screen did \
         not show, twice; typed 0: ";
      case
        "a RIGHT dropped between Boxes 12 and 13, both A: told by the \
         wallpaper, pressed again"
        (fun () ->
          let titles i = if i = 11 then "BOX12" else named master i in
          let f = make ~titles ~drop_after_rename:1 () in
          let o = enter master f in
          o ^ "; Box 13 " ^ f.titles.(12))
        "ok; typed 1: 12:A; Box 13 A";
      case "the entered code read back: nothing typed"
        (fun () -> recheck master (make ~titles:(named master) ()))
        "ok; typed 0";
      case "one title of another item's code: named, not retyped"
        (fun () -> recheck luxury (make ~titles:(named master) ()))
        "ace_code_wrong: Box 5's title reads \"G……o\", not \"Q……o\"; typed 0";
      case "a title that does not read is not the code"
        (fun () -> recheck master (make ~titles:(named master) ~unread:5 ()))
        "ace_code_wrong: Box 6's title reads no known name, not \"EEEJD!n\"; \
         typed 0";
      case "the code right, 0x0351 gone"
        (fun () ->
          recheck ~ace_there:false master (make ~titles:(named master) ()))
        "ace_not_in_slot: Box 3 slot 1 does not show species 0x0351; typed 0";
      case "the code right, no partner in Box 3 slot 2"
        (fun () ->
          recheck ~partner:false master (make ~titles:(named master) ()))
        "ace_partner_missing: Box 3 slot 2 shows no partner; typed 0";
      case "the code right, a Bad EGG on its way in Box 13"
        (fun () ->
          let f = make ~titles:(named master) () in
          f.slots.(12).(7) <- Some "?";
          recheck master f)
        "ace_box_not_empty: Box 13 slot 8 holds a Pokémon; typed 0";
      case "no Box 1 anywhere"
        (fun () -> enter master (make ~titles:(fun _ -> "?") ()))
        "ace_box_lost: no box title reads as Box 1; typed 0: ";
    ]

type run_result = Ok | Failed of string

let show_run_result = function
  | Ok -> "Ok"
  | Failed code -> Printf.sprintf "Failed %S" code

let run_with s f =
  match f s with
  | () -> Ok
  | exception Menu_input.Action_failed c -> Failed c.code

let stars_cases =
  let open OUnit2 in
  let open Matchers in
  [
    ( "check_boxes accepts Stars on Box 1" >:: fun _ ->
      let f = make ~stars_boxes:[ 1 ] () in
      assert_that
        (run_with (steps f) (fun s -> C.check_boxes s ~log:ignore table))
        (equal_to ~printer:show_run_result Ok) );
    ( "enter_code accepts Stars on Box 1" >:: fun _ ->
      let f = make ~titles:(named master) ~stars_boxes:[ 1 ] () in
      assert_that
        (run_with (steps f) (fun s -> C.enter_code s ~log:ignore table luxury))
        (equal_to ~printer:show_run_result Ok) );
    ( "enter_code with Stars on Box 1 retypes only changed boxes" >:: fun _ ->
      let f = make ~titles:(named master) ~stars_boxes:[ 1 ] () in
      ignore
        (run_with (steps f) (fun s -> C.enter_code s ~log:ignore table luxury));
      assert_that (List.rev f.typed)
        (elements_are [ equal_to ~printer:Fun.id "5:Q……o" ]) );
    ( "enter_code retries a dropped RIGHT from Box 1 Stars to Box 2" >:: fun _ ->
      let f =
        make ~titles:(named master) ~stars_boxes:[ 1 ] ~drop_after_rename:1 ()
      in
      f.titles.(0) <- "BOX1";
      let base = steps f in
      let unread_once = ref true in
      let s =
        {
          base with
          read_title =
            (fun cs ->
              if f.typed <> [] && !unread_once then (
                unread_once := false;
                None)
              else base.read_title cs);
        }
      in
      assert_that
        (run_with s (fun s -> C.enter_code s ~log:ignore table master))
        (equal_to ~printer:show_run_result Ok) );
    ( "check_boxes rejects Stars on Box 2" >:: fun _ ->
      let f = make ~stars_boxes:[ 2 ] () in
      assert_that
        (run_with (steps f) (fun s -> C.check_boxes s ~log:ignore table))
        (equal_to ~printer:show_run_result (Failed "ace_box_wallpaper")) );
    ( "enter_code rejects Stars on Box 2" >:: fun _ ->
      let f = make ~titles:(named master) ~stars_boxes:[ 2 ] () in
      assert_that
        (run_with (steps f) (fun s -> C.enter_code s ~log:ignore table luxury))
        (equal_to ~printer:show_run_result (Failed "ace_box_wallpaper")) );
  ]

let () = OUnit2.run_test_tt_main (OUnit2.( >::: ) "ace_code stars" stars_cases)
