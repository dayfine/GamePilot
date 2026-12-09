(* The Pokédex rewards and Exp. Candy program's colour readers
   (Pokedex_screen without its counts, Menu_rows, Bag_screen, Dialog_box,
   Yes_no, Overworld) on console A's frames of 2026-12-05 (images/dex-rewards: Scarlet
   in Traditional Chinese and Violet in English, each redacted to the probed
   boxes and saved as JPEG): the overworld, the Pokédex's home (two books on
   its shelf, and Violet's with three once Blueberry's opened), its books with
   rewards waiting and claimed, the rewards panel before its first message,
   with a message printing and finished, and once they are done, the main
   menu, the Bag on Medicines and Other Items, the item's submenu, the party
   pick, the quantity box, the level-up message, the Bag closed for an
   evolution and its first message, and a PP Up at the top: one frame per
   state and language. Each frame
   with its colours shifted one way as another capture card might show it
   (fixtures/dex-rewards.shifted.probes.jsonl, shift_frame.py --one), named
   <shift>/<frame>, reads as the frame itself. The thresholds' headroom over
   every frame is printed. *)

open OUnit2
open Matchers
open Sv_readers

type yes_no = Yes_no.t = On_yes | On_no | Not_shown [@@deriving show]

type dex =
  | Not_shown
  | Home of { books : int }
  | Book of { waiting : bool }
  | Rewards of { waiting : bool }
[@@deriving show]

type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]
type menu = Menu_rows.t = Party of int | Row of int [@@deriving show]

type bag = Bag_screen.t = {
  pocket : int option;
  row : int option;
  top_candy : bool;
  submenu_on_use : bool;
  quantity_box : bool;
  party_cursor : int option;
}
[@@deriving show]

type reading = {
  dex : dex;
  dialog : dialog;
  yes_no : yes_no;
  overworld : bool;
  menu : menu option;
  bag : bag;
}
[@@deriving show]

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let dex_of = function
  | Pokedex_screen.Not_shown -> Not_shown
  | Home { books; _ } -> Home { books }
  | Book b -> Book { waiting = b.rewards_waiting }
  | Rewards { rewards_waiting } -> Rewards { waiting = rewards_waiting }

let reading probes =
  let m = measurements probes in
  {
    dex = dex_of (Pokedex_screen.read m);
    dialog = Dialog_box.read m;
    yes_no = Yes_no.read m;
    overworld = Overworld.shown m;
    menu = Menu_rows.read m;
    bag = Bag_screen.read m;
  }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let nothing =
  {
    dex = Not_shown;
    dialog = No_dialog;
    yes_no = Yes_no.Not_shown;
    overworld = false;
    menu = None;
    bag = Bag_screen.closed;
  }

let dex d = { nothing with dex = d }

let other_items =
  {
    Bag_screen.closed with
    pocket = Some Bag_screen.other_items;
    row = Some 0;
    top_candy = true;
  }

let bag b = { nothing with bag = b }
let dimmed b = { b with row = None }

let level_up =
  {
    nothing with
    dialog = Finished;
    bag = { other_items with top_candy = false };
  }

let pp_up_top = { other_items with top_candy = false }

let expected =
  [
    ("scarlet-00-overworld", { nothing with overworld = true });
    ("scarlet-01-dex-home", dex (Home { books = 2 }));
    ("violet-01-dex-home", dex (Home { books = 2 }));
    ("violet-01-dex-home-3-books", dex (Home { books = 3 }));
    ("scarlet-02-dex-paldea", dex (Book { waiting = true }));
    ("violet-02-dex-paldea", dex (Book { waiting = true }));
    ( "scarlet-03-rewards-1",
      { (dex (Rewards { waiting = true })) with dialog = Finished } );
    ( "violet-03-rewards-01",
      { (dex (Rewards { waiting = true })) with dialog = Printing } );
    ("scarlet-03-rewards-21", dex (Rewards { waiting = false }));
    ("scarlet-06-k-rewards-01", dex (Rewards { waiting = true }));
    ("violet-06-k-rewards-45", dex (Rewards { waiting = false }));
    ("scarlet-07-book-after-r", dex (Book { waiting = false }));
    ("scarlet-09-menu", { nothing with menu = Some (Party 0) });
    ("violet-09-menu", { nothing with menu = Some (Party 0) });
    ( "scarlet-10-bag-open",
      bag { other_items with pocket = Some 0; top_candy = false } );
    ("scarlet-11-items-pocket", bag other_items);
    ("violet-11-items-pocket", bag other_items);
    ("scarlet-12-item-submenu", bag { other_items with submenu_on_use = true });
    ("violet-12-item-submenu", bag { other_items with submenu_on_use = true });
    ( "scarlet-13-pick-pokemon",
      {
        nothing with
        dialog = Printing;
        bag = { (dimmed other_items) with party_cursor = Some 1 };
      } );
    ( "violet-13-pick-pokemon",
      {
        nothing with
        dialog = Printing;
        bag = { (dimmed other_items) with party_cursor = Some 1 };
      } );
    ( "scarlet-14-quantity",
      bag { (dimmed other_items) with quantity_box = true } );
    ( "violet-15-quantity-max",
      bag { (dimmed other_items) with quantity_box = true } );
    ( "violet-16-use-01",
      { level_up with dialog = Printing; bag = dimmed level_up.bag } );
    ("scarlet-16-use-03", level_up);
    ("scarlet-17-after-1", nothing);
    ("scarlet-18-evo-04", { nothing with dialog = Finished });
    ("scarlet-24-m-after-1", bag pp_up_top);
  ]

let frames = fixture "dex-rewards"
let shifted = fixture "dex-rewards.shifted"

let every_frame_expected _ =
  assert_that
    (List.sort compare (List.map (fun (p, _) -> frame_name p) frames))
    (equal_to ~printer:(String.concat ", ")
       (List.sort compare (List.map fst expected)))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (List.length expected))

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (List.assoc_opt (frame_name path) expected)
    (is_some_and (equal_to ~printer:show_reading (reading probes)))

(* Each frame, plain and shifted, with what it should read. *)
let all_frames =
  List.filter_map
    (fun (path, probes) ->
      Option.map
        (fun want -> (want, measurements probes))
        (List.assoc_opt (frame_name path) expected))
    (frames @ shifted)

let shares id pick =
  List.filter_map
    (fun (want, m) -> if pick want then Switch.Color_share.read m id else None)
    all_frames

let colours id pick =
  List.filter_map
    (fun (want, m) -> if pick want then Switch.Box_color.read m id else None)
    all_frames

let low = List.fold_left Float.min Float.infinity
let high = List.fold_left Float.max 0.

(* A share read as lit at [limit]: the least where it should be lit, the most
   where it should not. *)
let share_line name id ~limit ~on ~off =
  Printf.printf "%s: lit >= %.2f, unlit <= %.2f (limit %.2f)\n" name
    (low (shares id on))
    (high (shares id off))
    limit

let waiting_book = function
  | { dex = Book { waiting }; _ } -> Some waiting
  | _ -> None

let waiting_panel = function
  | { dex = Rewards { waiting }; _ } -> Some waiting
  | _ -> None

let bag_open r = r.bag.pocket <> None

let colour_lines () =
  let open Switch.Solid_color in
  let dex_frames r = r.dex <> Not_shown in
  let header = colours "sv.dex.header" dex_frames in
  let navy =
    colours "sv.dex.book_bar" (fun r -> waiting_book r <> None)
    @ colours "sv.dex.rewards_panel" (fun r -> waiting_panel r <> None)
  in
  let pill =
    colours "sv.dex.home2.pill" (fun r -> r.dex = Home { books = 2 })
    @ colours "sv.dex.home3.pill" (fun r -> r.dex = Home { books = 3 })
  in
  (* The two-book box on a three-book home: the pill's corner over wood. *)
  let corner =
    colours "sv.dex.home2.pill" (fun r -> r.dex = Home { books = 3 })
  in
  let min_channel s = Float.min s.mean.r (Float.min s.mean.g s.mean.b) in
  Printf.printf
    "pokedex header: least channel >= %.1f (limit 205), stddevs <= %.1f (limit \
     20)\n"
    (low (List.map min_channel header))
    (high (List.map (fun s -> sum s.stddev) header));
  Printf.printf
    "pokedex navy: red <= %.1f (limit 50), green %.1f to %.1f (35 to 65), blue \
     %.1f to %.1f (52 to 85), stddevs <= %.1f (limit 12)\n"
    (high (List.map (fun s -> s.mean.r) navy))
    (low (List.map (fun s -> s.mean.g) navy))
    (high (List.map (fun s -> s.mean.g) navy))
    (low (List.map (fun s -> s.mean.b) navy))
    (high (List.map (fun s -> s.mean.b) navy))
    (high (List.map (fun s -> sum s.stddev) navy));
  Printf.printf
    "home pill: red %.1f to %.1f (90 to 145), green %.1f to %.1f (70 to 120), \
     blue %.1f to %.1f (58 to 100), stddevs <= %.1f (limit 45); two-book box \
     on three books: stddevs >= %.1f\n"
    (low (List.map (fun s -> s.mean.r) pill))
    (high (List.map (fun s -> s.mean.r) pill))
    (low (List.map (fun s -> s.mean.g) pill))
    (high (List.map (fun s -> s.mean.g) pill))
    (low (List.map (fun s -> s.mean.b) pill))
    (high (List.map (fun s -> s.mean.b) pill))
    (high (List.map (fun s -> sum s.stddev) pill))
    (low (List.map (fun s -> sum s.stddev) corner))

let bag_lines () =
  share_line "book dot" "sv.dex.book_dot" ~limit:0.35
    ~on:(fun r -> waiting_book r = Some true)
    ~off:(fun r -> waiting_book r = Some false);
  share_line "panel dot" "sv.dex.panel_dot" ~limit:0.35
    ~on:(fun r -> waiting_panel r = Some true)
    ~off:(fun r -> waiting_panel r = Some false);
  share_line "other items pocket" "sv.bag.pocket4" ~limit:0.25
    ~on:(fun r -> r.bag.pocket = Some Bag_screen.other_items)
    ~off:(fun r -> r.bag.pocket <> Some Bag_screen.other_items);
  share_line "list row 0" "sv.bag.row0" ~limit:0.4
    ~on:(fun r -> r.bag.row = Some 0)
    ~off:(fun r -> bag_open r && r.bag.row = None);
  share_line "top candy" "sv.bag.top_icon" ~limit:0.1
    ~on:(fun r -> r.bag.top_candy)
    ~off:(fun r -> bag_open r && not r.bag.top_candy);
  share_line "submenu use row" "sv.bag.use_row" ~limit:0.5
    ~on:(fun r -> r.bag.submenu_on_use)
    ~off:(fun r -> bag_open r && not r.bag.submenu_on_use);
  share_line "submenu blank" "sv.bag.submenu_blank" ~limit:0.45
    ~on:(fun r -> r.bag.submenu_on_use)
    ~off:(fun r -> bag_open r && not r.bag.submenu_on_use);
  share_line "quantity box" "sv.bag.quantity" ~limit:0.6
    ~on:(fun r -> r.bag.quantity_box)
    ~off:(fun r -> bag_open r && not r.bag.quantity_box);
  share_line "party cursor slot 1" "sv.bag.slot1" ~limit:0.12
    ~on:(fun r -> r.bag.party_cursor = Some 1)
    ~off:(fun r -> bag_open r && r.bag.party_cursor = None)

let headroom _ =
  colour_lines ();
  bag_lines ();
  assert_that (List.length all_frames)
    (equal_to ~printer:string_of_int (2 * List.length expected))

let () =
  run_test_tt_main
    ("SV Pokédex rewards and Exp. Candy screens"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted once" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
