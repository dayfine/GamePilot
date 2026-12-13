(* Box_party_moves over a fake box screen: the party column, 32 boxes of 5
   rows by 6 slots, a cursor that carries what Y picks up and drops it with A,
   the party closing up when a member leaves, and A on a Pokémon not carried
   opening its action menu (B shuts it). The header's number does not read
   with the cursor on the top row, where a name's tooltip covers it. Today's
   move: Violet's team into box 1 from box 32, and back out into the party;
   a Y the game drops; a menu that opens; and the checks that stop a run
   before it moves anything. *)

open OUnit2
open Matchers
module M = Sv_actions.Box_party_moves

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
    occupied = (fun p -> Some (p = s.at || content s p <> None));
  }
  [@@ocamlformat "disable"]

let game_steps s : M.game_steps =
  {
    read_view = (fun () -> Some (view s));
    press = press s;
    settle = ignore;
    log = ignore;
  }

let team = [ "Azumarill"; "Skeledirge"; "Sylveon"; "Iron Hands"; "Gholdengo" ]
let row0 b mons = (b, List.mapi (fun c m -> (0, c, m)) mons)
let row_of s b = Array.to_list (Array.sub (Hashtbl.find s.boxes b) 0 6)
let names = [%show: string option list]

let deposit_team _ =
  let s = screen ~box:32 ("Talonflame" :: team) [ (32, [ (0, 0, "Gardevoir") ]) ] in
  assert_that (M.deposit (game_steps s) ~box:1 ~row:0) (equal_to (Ok 5));
  assert_that s.party (equal_to ~printer:[%show: string list] [ "Talonflame" ]);
  assert_that (row_of s 1) (equal_to ~printer:names (List.map Option.some team @ [ None ]));
  assert_bool "no action menu" (not s.menu_opened);
  assert_that (List.length (List.filter (( = ) Wire.R) s.presses)) (equal_to ~printer:string_of_int 1)
  [@@ocamlformat "disable"]

let withdraw_team _ =
  let s = screen ~box:1 ~at:(Party 0) [ "Annihilape" ] [ row0 1 team ] in
  assert_that (M.withdraw (game_steps s) ~box:1 ~row:0 ~count:5) (equal_to (Ok ()));
  assert_that s.party (equal_to ~printer:[%show: string list] ("Annihilape" :: team));
  assert_that (row_of s 1) (equal_to ~printer:names (List.init 6 (fun _ -> None)));
  assert_bool "no action menu" (not s.menu_opened)
  [@@ocamlformat "disable"]

let dropped_y _ =
  let s = screen [ "Talonflame"; "Azumarill" ] [] in
  s.drop_next_y <- true;
  assert_that (M.deposit (game_steps s) ~box:1 ~row:2) (equal_to (Ok 1));
  assert_that (List.length (List.filter (( = ) Wire.Y) s.presses)) (equal_to ~printer:string_of_int 2)
  [@@ocamlformat "disable"]

(* A game where Y does nothing: A is never pressed, nothing opens. *)
let y_ignored _ =
  let s = screen [ "Talonflame"; "Azumarill" ] [] in
  let steps = { (game_steps s) with press = (fun b -> if b <> Wire.Y then press s b) } in
  assert_that (M.deposit steps ~box:1 ~row:0)
    (equal_to (Error "Y at party 1 did not take after 3 presses."));
  assert_bool "A never pressed" (not (List.mem Wire.A s.presses))
  [@@ocamlformat "disable"]

(* A game whose Y opens the menu: B shuts it and the run stops. *)
let menu_opens _ =
  let s = screen [ "Talonflame"; "Azumarill" ] [] in
  let steps = { (game_steps s) with press = (fun b -> if b = Wire.Y then (s.menu <- true; s.presses <- b :: s.presses) else press s b) } in
  assert_that (M.deposit steps ~box:1 ~row:0)
    (equal_to (Error "a Pokémon's action menu opened at party 1; closed with B."));
  assert_bool "menu shut" (not s.menu)
  [@@ocamlformat "disable"]

let refuses name run want = name >:: fun _ -> assert_that (run ()) want

let row_taken () =
  let s = screen ("Talonflame" :: team) [ (1, [ (0, 3, "Gardevoir") ]) ] in
  let r = M.deposit (game_steps s) ~box:1 ~row:0 in
  assert_bool "nothing picked up" (not (List.mem Wire.Y s.presses));
  r

let lead_alone () =
  M.deposit (game_steps (screen [ "Talonflame" ] [])) ~box:1 ~row:0

let no_room () =
  M.withdraw
    (game_steps (screen [ "Talonflame"; "Gardevoir" ] [ row0 1 team ]))
    ~box:1 ~row:0 ~count:5

let empty_slot () =
  M.withdraw
    (game_steps (screen [ "Talonflame" ] [ row0 1 [ "Azumarill" ] ]))
    ~box:1 ~row:0 ~count:2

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
           "Y that never takes: A never pressed" >:: y_ignored;
           "a menu that opens is shut with B" >:: menu_opens;
           refuses "a taken slot in the row" row_taken
             (equal_to (Error "box slots cell 0,0, cell 0,1, cell 0,2, cell 0,3, cell 0,4 are not all empty."));
           refuses "the lead alone" lead_alone
             (equal_to (Error "the party holds the lead alone."));
           refuses "no room in the party" no_room
             (equal_to (Error "the party of 2 has no room for 5."));
           refuses "an empty slot to withdraw" empty_slot
             (equal_to (Error "box slots cell 0,0, cell 0,1 are not all filled."));
           box_press "32 to 1 is R" ~current:32 ~target:1 (Some R);
           box_press "1 to 32 is L" ~current:1 ~target:32 (Some L);
           box_press "there" ~current:5 ~target:5 None;
         ])
  [@@ocamlformat "disable"]
