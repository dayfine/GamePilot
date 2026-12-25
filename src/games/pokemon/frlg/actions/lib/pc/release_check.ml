module F = Pokemon_engine.Failure

type summary = { species : string option; shiny : bool }
type message = Selected | Question | Released | Bye_bye
type answer = Yes | No

type game_steps = {
  box : Box_to_party.game_steps;
  panel_occupied : unit -> bool option;
  title_boxes : unit -> int list;
  menu_label : unit -> string option;
  read_message : string -> message option;
  read_answer : unit -> answer option;
  read_summary : unit -> summary option;
  wait : unit -> unit;
}

let ( let* ) = Result.bind
let fail code detail = Error (F.cause code detail)

(* The Pokémon itself is the reason: another attempt would meet it again. *)
let refuse code detail = Error (F.cause ~repeats:true code detail)

(* How often a dropped press is made in all. *)
let presses = 3
let menu_looks = 8
let summary_looks = 16

(* Summary looks that must name one species in a row, so the star is looked for
   on a page whose fade-in is over. *)
let looks_alike = 3

(* DOWN presses for one label: the six rows twice, as the cursor wraps. *)
let cursor_presses = 12

let rec until steps ~looks read =
  match read () with
  | Some _ as found -> found
  | None when looks <= 1 -> None
  | None ->
      steps.wait ();
      until steps ~looks:(looks - 1) read

let press_to steps button ~looks ~still read =
  let rec go left =
    steps.box.move.press button;
    match until steps ~looks read with
    | None when left > 1 && still () -> go (left - 1)
    | found -> found
  in
  go presses

let grab_menu steps = steps.box.move.read_menu_row0 () = Some "MOVE"

(* A goes in again only with neither menu nor message up: on an open menu it
   would pick MOVE. *)
let open_menu steps ~where species =
  let selected () = steps.read_message species = Some Selected in
  let opened () = if grab_menu steps && selected () then Some () else None in
  let still () =
    steps.box.move.read_menu_row0 () = None
    && steps.read_message species = None
    && steps.panel_occupied () = Some true
  in
  match press_to steps Wire.A ~looks:menu_looks ~still opened with
  | Some () -> Ok ()
  | None when grab_menu steps ->
      refuse "release_nicknamed"
        (Printf.sprintf
           "%s: the menu does not say this %s is selected by its species name"
           where species)
  | None ->
      fail "release_menu_unread"
        (Printf.sprintf "%s: the %s's menu did not show" where species)

let to_label steps ~where label =
  let rec go left =
    if steps.menu_label () = Some label then Ok ()
    else if left = 0 then
      fail "release_menu_unread"
        (Printf.sprintf "%s: the cursor never read on %s" where label)
    else (
      steps.box.move.press Wire.Down;
      go (left - 1))
  in
  go cursor_presses

let listed_species steps ~throwaway ~where =
  match Box_grab.read_species steps.box.move with
  | None -> refuse "release_unread" (where ^ ": the species did not read")
  | Some s when s = Party_species.egg ->
      refuse "release_egg" (where ^ " is an egg")
  | Some s when List.mem s throwaway -> Ok s
  | Some s ->
      refuse "release_not_listed"
        (Printf.sprintf "%s: %s is not a throwaway species (%s)" where s
           (String.concat ", " throwaway))

let holds_nothing steps ~where species =
  match steps.box.holds_item () with
  | Some false -> Ok ()
  | Some true ->
      refuse "release_holds_item"
        (Printf.sprintf "%s: the %s holds an item" where species)
  | None -> refuse "release_unread" (where ^ ": the held-item line did not read")

(* The species the page names in [looks_alike] looks in a row, and whether any
   look showed the star. *)
let settled_summary steps =
  let rec go ~looks ~alike ~shiny last =
    let again = go ~looks:(looks - 1) in
    match steps.read_summary () with
    | _ when looks = 0 -> None
    | Some { species = Some s; shiny = star } ->
        let alike = if last = Some s then alike + 1 else 1 in
        let shiny = shiny || star in
        if alike = looks_alike then Some (s, shiny)
        else (
          steps.wait ();
          again ~alike ~shiny (Some s))
    | page ->
        let star = Option.fold ~none:false ~some:(fun p -> p.shiny) page in
        steps.wait ();
        again ~alike:0 ~shiny:(shiny || star) None
  in
  go ~looks:summary_looks ~alike:0 ~shiny:false None

(* The summary's reading, the box screen back with the hand on the Pokémon. *)
let look_at_summary steps ~where species =
  let* () = open_menu steps ~where species in
  let* () = to_label steps ~where "SUMMARY" in
  let page = press_to steps Wire.A ~looks:summary_looks in
  let still () = steps.menu_label () = Some "SUMMARY" in
  match page ~still steps.read_summary with
  | None -> fail "release_unread" (where ^ ": the summary did not show")
  | Some _ -> (
      let reading = settled_summary steps in
      let back () =
        if steps.box.move.read_species () = Some species then Some () else None
      in
      let still () = steps.read_summary () <> None in
      match press_to steps Wire.B ~looks:summary_looks ~still back with
      | Some () -> Ok reading
      | None -> fail "release_unread" (where ^ ": the summary did not close"))

let not_shiny steps ~where species =
  let* reading = look_at_summary steps ~where species in
  match reading with
  | Some (_, true) ->
      refuse "release_shiny"
        (Printf.sprintf "%s: the %s is shiny" where species)
  | Some (s, false) when s = species -> Ok ()
  | Some (s, false) ->
      fail "release_unread"
        (Printf.sprintf "%s: the box names %s, its summary %s" where species s)
  | None -> fail "release_unread" (where ^ ": the summary did not read")

let check steps ~throwaway ~where =
  let* species = listed_species steps ~throwaway ~where in
  let* () = holds_nothing steps ~where species in
  let* () = not_shiny steps ~where species in
  Ok species
