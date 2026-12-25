(* A fake PC for Box_census_steps: the boxes' contents, the hand moved by each
   press as the game moves it, and the looks the census would read (PKMN DATA
   under the hand, the grid of occupied slots with the hand's shadow and
   outline on it, the Pokémon's menu, its summary, the way out). *)

open Frlg_actions
module P = Box_census_steps
module W = Pc_withdraw_steps
module R = Box_census_route

let show_press = Pc_deposit_steps.press_to_string

(* What a slot holds: a Pokémon (species, shiny), an egg (PKMN DATA names no
   species, its summary does), or a glitch Pokémon (no box screen reads). *)
type cell = Mon of string * bool | Egg | Glitch
type screen = Box | Menu of int | Summary | Out of int

type t = {
  cells : (int * int * cell) list;  (** Box, row-major slot, what it holds. *)
  ghosts : (int * int) list;  (** Slots the grid misreads as occupied. *)
  flicker : bool;  (** The grid never reads twice alike. *)
  mutable box : int;
  mutable hand : R.hand;
  mutable screen : screen;
  mutable looks : int;
  mutable errors : string list;
}

let make ?(ghosts = []) ?(flicker = false) cells =
  {
    cells;
    ghosts;
    flicker;
    box = 0;
    hand = Slot 0;
    screen = Box;
    looks = 0;
    errors = [];
  }

let look_of ?species ?panel_empty ?cursor ?label ?grid ?menu s : P.look =
  {
    box =
      {
        view = { screen = s; cursor };
        label;
        species;
        panel_empty;
        holds_item = Option.map (fun _ -> false) species;
      };
    grid;
    menu;
    summary = None;
  }

let to_box =
  [
    look_of Overworld;
    look_of Text;
    look_of Pc_list ~cursor:0 ~label:"BILL'S PC";
    look_of Text;
    look_of Storage_menu ~cursor:0 ~label:W.withdraw_row;
    look_of Storage_menu ~cursor:1 ~label:"DEPOSIT POKéMON";
    look_of Storage_menu ~cursor:2 ~label:"MOVE POKéMON";
  ]

let out =
  [
    look_of Yes_no ~cursor:0;
    look_of Storage_menu ~cursor:2 ~label:"MOVE POKéMON";
    look_of Pc_list ~cursor:0 ~label:"BILL'S PC";
    look_of Overworld;
  ]

let cell pc b p =
  List.find_map
    (fun (b', p', c) -> if b' = b && p' = p then Some c else None)
    pc.cells

(* The grid as the reader sees it: the hand's slot and the one above it read
   as occupied too (its shadow, its outline). *)
let grid pc =
  let spoiled = match pc.hand with Title -> [] | Slot p -> [ p; p - 6 ] in
  List.init 30 (fun p ->
      cell pc pc.box p <> None
      || List.mem p spoiled
      || List.mem (pc.box, p) pc.ghosts
      || (pc.flicker && pc.looks mod 2 = 0 && p = 29))

let box_look pc =
  let grid = grid pc in
  match pc.hand with
  | Title -> look_of Box_grid ~panel_empty:true ~grid
  | Slot p -> (
      match cell pc pc.box p with
      | Some (Mon (s, _)) ->
          look_of Overworld ~species:s ~panel_empty:false ~grid
      | Some Egg -> look_of Box_grid ~panel_empty:false ~grid
      | Some Glitch -> look_of Overworld ~panel_empty:false ~grid
      | None -> look_of Box_grid ~panel_empty:true ~grid)

let summary_look pc : P.look =
  let species, shiny =
    match pc.hand with
    | Slot p -> (
        match cell pc pc.box p with
        | Some (Mon (s, shiny)) -> (Some s, shiny)
        | Some Egg -> (Some "egg", false)
        | _ -> (None, false))
    | Title -> (None, false)
  in
  { (look_of Other) with summary = Some { species; level = None; shiny } }

(* Pc_screen names no menu of MOVE's: a box screen, or its Pokémon's data. *)
let menu_look row label = look_of Box_grid ~menu:{ row; label = Some label }

let look pc =
  pc.looks <- pc.looks + 1;
  match pc.screen with
  | Box -> box_look pc
  | Menu 0 -> menu_look 0 "MOVE"
  | Menu c -> menu_look c "SUMMARY"
  | Summary -> summary_look pc
  | Out k -> List.nth out (min k (List.length out - 1))

let error pc why = pc.errors <- why :: pc.errors

(* The hand as pokefirered moves it: DOWN from the title to the third slot, UP
   from the first row to the title, around a row's ends, and never off the
   last row in this test. *)
let move pc (p : Pc_deposit_steps.press) =
  match (pc.hand, p) with
  | Title, Down -> pc.hand <- Slot 2
  | Title, Box_right -> pc.box <- (pc.box + 1) mod P.total_boxes
  | Title, _ -> error pc ("pressed " ^ show_press p ^ " on the title")
  | Slot _, Box_title -> pc.hand <- Title
  | Slot s, Up -> pc.hand <- (if s < 6 then Title else Slot (s - 6))
  | Slot s, Down when s >= 24 -> error pc "DOWN off the last row"
  | Slot s, Down -> pc.hand <- Slot (s + 6)
  | Slot s, Right -> pc.hand <- Slot (if s mod 6 = 5 then s - 5 else s + 1)
  | Slot s, Left -> pc.hand <- Slot (if s mod 6 = 0 then s + 5 else s - 1)
  | Slot _, _ -> error pc ("pressed " ^ show_press p ^ " on a slot")

let press pc (p : Pc_deposit_steps.press) =
  match (pc.screen, p) with
  | _, (Wait | Done | Fail _) -> ()
  | Box, A -> pc.screen <- Menu 0
  | Box, B -> pc.screen <- Out 0
  | Box, p -> move pc p
  | Menu 0, Down -> pc.screen <- Menu 1
  | Menu 1, A -> pc.screen <- Summary
  | Summary, B -> pc.screen <- Box
  | Out k, _ -> pc.screen <- Out (k + 1)
  | _ -> error pc ("pressed " ^ show_press p ^ " off the box")

(* The census on the fake PC from the overworld, to Done or Fail or 3000
   looks: its presses after the PC's opening, its entries, the looks taken
   and the census at the end. *)
let census ?(check = fun _ -> false) pc =
  let t =
    List.fold_left (fun t l -> fst (P.next t l)) (P.start ~check) to_box
  in
  let rec go t acc n =
    let t, p = P.next t (look pc) in
    press pc p;
    match p with
    | (Done | Fail _) as p -> (t, List.rev (p :: acc))
    | p when n >= 3000 -> (t, List.rev (p :: acc))
    | p -> go t (p :: acc) (n + 1)
  in
  let t, presses = go t [] 0 in
  (presses, P.entries t, t)
