(* Box_party_moves over a fake box screen: the party column, 32 boxes of 5
   rows by 6 slots, a cursor that carries what Y picks up and drops it with A,
   the party closing up when a member leaves, and A on a Pokémon not carried
   opening its action menu (B shuts it). The header's number does not read
   with the cursor on the top row, where a name's tooltip covers it, and the
   cursor's own slot does not read. Today's move: Violet's team into the
   transfer zone (box 1's top row) from box 32, and back out into the party;
   a Y the game drops; a menu that opens; and the checks that stop a run
   before it moves anything, among them the scattered box a hand move in
   HOME left on 2026-12-13. *)

open OUnit2
open Matchers
module M = Sv_actions.Box_party_moves
module Z = Sv_rules.Transfer_zone

type place = M.place

type screen = {
  mutable party : string list;
  boxes : (int, string option array) Hashtbl.t; (* 30 slots, row by row *)
  mutable box : int;
  mutable at : place;
  mutable carried : (string * place) option;
  mutable menu : bool;
  mutable menu_opened : bool;
  mutable presses : Wire.button list;
  mutable drop_next_y : bool;
}

let slots s = Hashtbl.find s.boxes s.box
let index row col = (row * 6) + col

let screen ?(box = 1) ?(at : place = Cell { row = 0; col = 0 }) party grids =
  let boxes = Hashtbl.create 32 in
  List.iter (fun b -> Hashtbl.replace boxes b (Array.make 30 None)) (List.init 32 succ);
  List.iter (fun (b, cells) -> List.iter (fun (r, c, mon) -> (Hashtbl.find boxes b).(index r c) <- Some mon) cells) grids;
  { party; boxes; box; at; carried = None; menu = false; menu_opened = false; presses = []; drop_next_y = false }
  [@@ocamlformat "disable"]

let held s p =
  match s.carried with Some (_, o) when o = p -> true | _ -> false

let content s (p : place) =
  if held s p then None
  else
    match p with
    | Party k -> List.nth_opt s.party k
    | Cell { row; col } -> (slots s).(index row col)

let remove_origin s (o : place) =
  match o with
  | Party k -> s.party <- List.filteri (fun i _ -> i <> k) s.party
  | Cell { row; col } -> (slots s).(index row col) <- None

let put s (p : place) mon =
  match p with
  | Party k when k >= List.length s.party -> s.party <- s.party @ [ mon ]
  | Party k ->
      s.party <- List.mapi (fun i m -> if i = k then mon else m) s.party
  | Cell { row; col } -> (slots s).(index row col) <- Some mon

let move_cursor s (b : Wire.button) =
  s.at <-
    (match (b, s.at) with
    | Up, Party k -> Party (max 0 (k - 1))
    | Down, Party k -> Party (min 5 (k + 1))
    | Right, Party k -> Cell { row = min k 4; col = 0 }
    | Left, Cell { row; col = 0 } -> Party row
    | Left, Cell c -> Cell { c with col = c.col - 1 }
    | Right, Cell c -> Cell { c with col = min 5 (c.col + 1) }
    | Up, Cell c -> Cell { c with row = max 0 (c.row - 1) }
    | Down, Cell c -> Cell { c with row = min 4 (c.row + 1) }
    | _, p -> p)

let press_y s =
  if s.drop_next_y then s.drop_next_y <- false
  else
    match (s.carried, content s s.at) with
    | None, Some mon -> s.carried <- Some (mon, s.at)
    | _ -> ()

(* A drop on an empty slot moves; the party closes up after. *)
let press_a s =
  match (s.carried, content s s.at) with
  | Some (mon, origin), None ->
      s.carried <- None;
      remove_origin s origin;
      let at =
        match (origin, s.at) with
        | Party o, Party k when k > o -> Sv_readers.Box_screen.Party (k - 1)
        | _ -> s.at
      in
      put s at mon
  | None, Some _ ->
      s.menu <- true;
      s.menu_opened <- true
  | _ -> ()

let press s (b : Wire.button) =
  s.presses <- b :: s.presses;
  match b with
  | _ when s.menu -> if b = B then s.menu <- false
  | Y -> press_y s
  | A -> press_a s
  | R -> s.box <- (s.box mod 32) + 1
  | L -> s.box <- ((s.box + 30) mod 32) + 1
  | _ -> move_cursor s b

let view s : M.view =
  let tooltip = match s.at with Cell { row = 0; col } -> col >= 2 && content s s.at <> None | _ -> false in
  {
    cursor = Some s.at;
    holding = s.carried <> None;
    menu_open = s.menu;
    box = (if tooltip then None else Some s.box);
    occupied = (fun p -> if p = s.at then None else Some (content s p <> None));
  }
  [@@ocamlformat "disable"]

let game_steps s : M.game_steps =
  {
    read_view = (fun () -> Some (view s));
    press = press s;
    settle = ignore;
    log = ignore;
  }

let zone ?(box = 1) ?(row = 0) count = Result.get_ok (Z.make ~box ~row ~count)
let team = [ "Azumarill"; "Skeledirge"; "Sylveon"; "Iron Hands"; "Gholdengo" ]
let row0 b mons = (b, List.mapi (fun c m -> (0, c, m)) mons)
let row_of s b = Array.to_list (Array.sub (Hashtbl.find s.boxes b) 0 6)
let names = [%show: string option list]

let deposit_team _ =
  let s = screen ~box:32 ("Talonflame" :: team) [ (32, [ (0, 0, "Gardevoir") ]) ] in
  assert_that (M.deposit (game_steps s) (zone 5)) (equal_to (Ok ()));
  assert_that s.party (equal_to ~printer:[%show: string list] [ "Talonflame" ]);
  assert_that (row_of s 1) (equal_to ~printer:names (List.map Option.some team @ [ None ]));
  assert_bool "no action menu" (not s.menu_opened);
  assert_that (List.length (List.filter (( = ) Wire.R) s.presses)) (equal_to ~printer:string_of_int 1)
  [@@ocamlformat "disable"]

let withdraw_team _ =
  let s = screen ~box:1 ~at:(Party 0) [ "Annihilape" ] [ row0 1 team ] in
  assert_that (M.withdraw (game_steps s) (zone 5)) (equal_to (Ok ()));
  assert_that s.party (equal_to ~printer:[%show: string list] ("Annihilape" :: team));
  assert_that (row_of s 1) (equal_to ~printer:names (List.init 6 (fun _ -> None)));
  assert_bool "no action menu" (not s.menu_opened)
  [@@ocamlformat "disable"]

let dropped_y _ =
  let s = screen [ "Talonflame"; "Azumarill" ] [] in
  s.drop_next_y <- true;
  assert_that (M.deposit (game_steps s) (zone ~row:2 1)) (equal_to (Ok ()));
  assert_that (List.length (List.filter (( = ) Wire.Y) s.presses)) (equal_to ~printer:string_of_int 2)
  [@@ocamlformat "disable"]

(* Right after a pick-up the carried Pokémon slides over the highlight: the
   cursor reads nothing once, and is read again after the screen settles. *)
let cursor_hidden_after_y _ =
  let s = screen [ "Talonflame"; "Azumarill"; "Sylveon" ] [] in
  let hidden = ref 0 in
  let steps =
    { (game_steps s) with
      press = (fun b -> press s b; if b = Wire.Y then hidden := 2);
      read_view = (fun () -> let v = view s in if !hidden > 0 then (decr hidden; Some { v with cursor = None }) else Some v) }
  in
  assert_that (M.deposit steps (zone 2)) (equal_to (Ok ()));
  assert_that (row_of s 1) (equal_to ~printer:names [ Some "Azumarill"; Some "Sylveon"; None; None; None; None ])
  [@@ocamlformat "disable"]

(* A game where Y does nothing: A is never pressed, nothing opens. *)
let y_ignored _ =
  let s = screen [ "Talonflame"; "Azumarill" ] [] in
  let steps = { (game_steps s) with press = (fun b -> if b <> Wire.Y then press s b) } in
  assert_that (M.deposit steps (zone 1))
    (equal_to (Error "Y at party 1 did not take after 3 presses."));
  assert_bool "A never pressed" (not (List.mem Wire.A s.presses))
  [@@ocamlformat "disable"]

(* A game whose Y opens the menu: B shuts it and the run stops. *)
let menu_opens _ =
  let s = screen [ "Talonflame"; "Azumarill" ] [] in
  let steps = { (game_steps s) with press = (fun b -> if b = Wire.Y then (s.menu <- true; s.presses <- b :: s.presses) else press s b) } in
  assert_that (M.deposit steps (zone 1))
    (equal_to (Error "a Pokémon's action menu opened at party 1; closed with B."));
  assert_bool "menu shut" (not s.menu)
  [@@ocamlformat "disable"]

let refuses name run want = name >:: fun _ -> assert_that (run ()) want

let row_taken () =
  let s = screen ("Talonflame" :: team) [ (1, [ (0, 3, "Gardevoir") ]) ] in
  let r = M.deposit (game_steps s) (zone 5) in
  assert_bool "nothing picked up" (not (List.mem Wire.Y s.presses));
  r

let lead_alone () = M.deposit (game_steps (screen [ "Talonflame" ] [])) (zone 1)

let short_party () =
  M.deposit (game_steps (screen [ "Talonflame"; "Azumarill" ] [])) (zone 5)

let no_room () =
  M.withdraw
    (game_steps (screen [ "Talonflame"; "Gardevoir" ] [ row0 1 team ]))
    (zone 5)

let empty_slot () =
  M.withdraw
    (game_steps (screen [ "Talonflame" ] [ row0 1 [ "Azumarill" ] ]))
    (zone 2)

(* Box 1 as a hand move in HOME left it on 2026-12-13: the team scattered
   over rows 0, 1, 3 and 4, the zone holding one. Nothing is picked up. *)
let scattered () =
  let s = screen ~at:(Party 0) [ "Annihilape" ]
    [ (1, [ (0, 0, "Azumarill"); (1, 0, "Skeledirge"); (3, 1, "Sylveon"); (3, 2, "Iron Hands"); (4, 1, "Gholdengo") ]) ] in
  let r = M.withdraw (game_steps s) (zone 5) in
  assert_bool "nothing picked up" (not (List.mem Wire.Y s.presses));
  r
  [@@ocamlformat "disable"]

let zone_reads name check reads want =
  name >:: fun _ ->
  assert_that
    (check (zone 3) ~slot:(fun col -> List.nth reads col))
    (equal_to ~printer:[%show: (unit, string) result] want)

let default_zone _ =
  assert_that (Result.map Z.to_string (Z.default ~count:5))
    (equal_to ~printer:[%show: (string, string) result] (Ok "transfer zone box 31 row 0"))
  [@@ocamlformat "disable"]

let zone_made name ~box ~row ~count want =
  name >:: fun _ ->
  assert_that
    (Result.map Z.to_string (Z.make ~box ~row ~count))
    (equal_to ~printer:[%show: (string, string) result] want)

let box_press name ~current ~target want =
  name >:: fun _ ->
  assert_that
    (M.box_press ~current ~target)
    (equal_to
       ~printer:(Option.fold ~none:"none" ~some:Wire.string_of_button)
       want)

let () =
  run_test_tt_main
    ("SV box screen's party moves"
    >::: [
           "today's team into box 1 from box 32" >:: deposit_team;
           "the team back into the party" >:: withdraw_team;
           "a Y the game drops is pressed again" >:: dropped_y;
           "a cursor hidden after Y is read again" >:: cursor_hidden_after_y;
           "Y that never takes: A never pressed" >:: y_ignored;
           "a menu that opens is shut with B" >:: menu_opens;
           refuses "a taken slot in the row" row_taken
             (equal_to (Error "transfer zone box 1 row 0 slot 3 not empty."));
           refuses "the lead alone" lead_alone
             (equal_to (Error "the party of 1 has no 1 to deposit after the lead."));
           refuses "fewer than the zone after the lead" short_party
             (equal_to (Error "the party of 2 has no 5 to deposit after the lead."));
           refuses "no room in the party" no_room
             (equal_to (Error "the party of 2 has no room for 5."));
           refuses "an empty slot to withdraw" empty_slot
             (equal_to (Error "transfer zone box 1 row 0 slot 1 not filled."));
           refuses "a scattered box" scattered
             (equal_to (Error "transfer zone box 1 row 0 slot 1 not filled."));
           zone_reads "an empty zone" Z.check_empty [ Some false; Some false; Some false ] (Ok ());
           zone_reads "a filled slot" Z.check_empty [ Some false; Some true; Some false ]
             (Error "transfer zone box 1 row 0 slot 1 not empty.");
           zone_reads "a slot not read" Z.check_filled [ Some true; Some true; None ]
             (Error "transfer zone box 1 row 0 slot 2 not read.");
           zone_made "box 1, row 0" ~box:1 ~row:0 ~count:5 (Ok "transfer zone box 1 row 0");
           "the default zone is box 31's top row" >:: default_zone;
           zone_made "box 33" ~box:33 ~row:0 ~count:5 (Error "transfer zone: box 33 is not 1 to 32.");
           zone_made "row 5" ~box:1 ~row:5 ~count:5 (Error "transfer zone: row 5 is not 0 to 4.");
           zone_made "7 slots" ~box:1 ~row:0 ~count:7 (Error "transfer zone: 7 slots is not 1 to 6.");
           box_press "32 to 1 is R" ~current:32 ~target:1 (Some R);
           box_press "1 to 32 is L" ~current:1 ~target:32 (Some L);
           box_press "there" ~current:5 ~target:5 None;
         ])
  [@@ocamlformat "disable"]
