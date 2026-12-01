open Frlg_readers

let box_screen (v : Pc_screen.view) =
  match v.screen with Box_grid | Overworld -> true | _ -> false

let nothing : Pc_box_walk.look =
  {
    view = { screen = Other; cursor = None };
    label = None;
    species = None;
    panel_empty = None;
    holds_item = None;
  }

(* PKMN DATA's species, whether it is blank and whether it names an item, on
   a box screen only. *)
let panel m : Pc_box_walk.look -> Pc_box_walk.look =
 fun l ->
  {
    l with
    species = Pc_deposit.species_shown ();
    panel_empty = Option.map not (Pc_box_screen.panel_occupied m);
    holds_item = Pc_box_screen.holds_item m;
  }

let look_at m : Pc_box_walk.look =
  let view = Pc_screen.read m in
  let l = { nothing with view; label = Pc_deposit.label view } in
  if box_screen view then panel m l else l

let look () = Option.fold ~none:nothing ~some:look_at (Effects.read ())

let describe (l : Pc_box_walk.look) =
  Printf.sprintf "%s (cursor %s%s%s%s)"
    (Pc_screen.screen_name l.view.screen)
    (Option.fold ~none:"-" ~some:string_of_int l.view.cursor)
    (Option.fold ~none:"" ~some:(fun s -> ", " ^ s) l.label)
    (Option.fold ~none:"" ~some:(fun s -> ", " ^ s) l.species)
    (match l.holds_item with
    | Some true -> ", holds an item"
    | Some false -> ", holds nothing"
    | None -> "")
