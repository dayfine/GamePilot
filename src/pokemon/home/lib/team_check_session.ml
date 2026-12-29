module B = Box_view

let ( let* ) = Result.bind

type config = { box : int; slots : int list; template_boxes : int list }

type game_steps = {
  open_box : int -> (Effects.measurements, string) result;
  log : string -> unit;
}

let row_slots row =
  List.init B.columns (fun c -> ((row - 1) * B.columns) + c + 1)

let slots_per_box = B.columns * B.slot_rows

(* The [i]th box of the living dex, from 0. *)
let living_dex_box i = Icon_templates.first_living_box + (2 * i)

let living_dex_boxes =
  let last = (Icon_templates.last_national_dex - 1) / slots_per_box in
  List.init (last + 1) living_dex_box

let living_dex_place national_dex =
  let i = national_dex - 1 in
  (living_dex_box (i / slots_per_box), (i mod slots_per_box) + 1)

let harvest steps box =
  let* m = steps.open_box box in
  let templates =
    Icon_templates.harvest ~box
      ~species:(fun slot -> Icon_templates.living_dex_species ~box ~slot)
      m
  in
  steps.log
    (Printf.sprintf "HOME box %d: %d icon templates." box
       (List.length templates));
  Ok templates

let harvest_all steps boxes =
  let* rev =
    List.fold_left
      (fun acc box ->
        let* acc = acc in
        let* ts = harvest steps box in
        Ok (List.rev_append ts acc))
      (Ok []) boxes
  in
  Ok (List.rev rev)

let no_template (m : Team_check.member) =
  let box, slot = living_dex_place m.national_dex in
  Printf.sprintf
    "no icon template for %s (#%04d): the living dex's box %d slot %d did not \
     read filled, or that box was not harvested"
    m.species m.national_dex box slot

let check_templates team templates =
  let has (m : Team_check.member) =
    List.exists
      (fun (t : Icon_templates.t) -> t.national_dex = m.national_dex)
      templates
  in
  match List.find_opt (fun m -> not (has m)) team with
  | Some m -> Error (no_template m)
  | None -> Ok ()

let read_slot matcher m slot =
  {
    Team_check.slot;
    reading = Icon_match.read matcher m (Icon_templates.slot_of_number slot);
  }

let check steps cfg team =
  let* templates = harvest_all steps cfg.template_boxes in
  let* () = check_templates team templates in
  let matcher = Icon_match.prepare templates in
  let* m = steps.open_box cfg.box in
  let verdict =
    Team_check.check team (List.map (read_slot matcher m) cfg.slots)
  in
  List.iter steps.log (Team_check.report team verdict);
  Ok verdict

let settle_ms = 500
let read_ms = 2000

let open_box target =
  let* () = Box_pane.goto_home_box target in
  Switch.Switch_presses.wait settle_ms;
  match
    Effects.await ~timeout_ms:read_ms (fun m -> B.number m = Some target)
  with
  | Holds m -> Ok m
  | Timeout ->
      Error (Printf.sprintf "HOME box %d did not read after paging" target)

let close ~log ~picture =
  log "Closing Pokémon HOME (nothing moved, not saved).";
  Switch.Game_entry.close_game ~log ~picture Home_tile.tile_color

let launch_and_check ~log ~picture (t : Home_bank.templates) box_templates cfg
    team =
  let game_icon = Effects.upload_template t.game_icon in
  Effects.with_probes
    (B.probes box_templates @ Box_icon.probes ())
    (fun () ->
      let* () =
        Home_launch.to_boxes ~log ~picture ~home_art:t.home_art
          ~home_title:t.home_title ~game_icon
      in
      let checked = check { open_box; log } cfg team in
      match (checked, close ~log ~picture) with
      | Error e, Error closing -> Error (e ^ "; closing HOME: " ^ closing)
      | Error e, Ok () | Ok _, Error e -> Error e
      | Ok verdict, Ok () -> Ok verdict)

let run ~log ~picture (t : Home_bank.templates) cfg team =
  let box_templates =
    if Switch.Picture_box.native picture then Some (Home_bank.upload t)
    else None
  in
  match box_templates with
  | None -> Error Home_bank.not_native
  | Some bt when not (B.complete bt) -> Error Home_bank.no_digits
  | Some bt -> launch_and_check ~log ~picture t bt cfg team
