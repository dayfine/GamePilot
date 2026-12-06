module Input = Sv_actions.Story_input
module L = Pokemon_battle.Level_up

type screen = {
  dialog : Sv_readers.Dialog_box.t;
  yes_no : Sv_readers.Yes_no.t;
  bag : Sv_readers.Bag_screen.t;
}

let list_ready s =
  s.dialog = No_dialog
  && s.bag.pocket = Some Sv_readers.Bag_screen.other_items
  && s.bag.row <> None && (not s.bag.submenu_on_use) && (not s.bag.quantity_box)
  && s.bag.party_cursor = None

let look_ms = 30000

(* Where a use has got to. *)
type progress = {
  mutable exp_told : bool;  (** the first message reported *)
  mutable bag_left : bool;  (** the Bag closed: an evolution comes *)
  mutable scene_told : bool;  (** the evolution reported *)
}

let rec next ~read_screen ~submit ~now ~slot p deadline =
  let again () = next ~read_screen ~submit ~now ~slot p deadline in
  let s = read_screen () in
  if now () > deadline then L.Timed_out
  else if s.yes_no <> Not_shown && s.dialog <> No_dialog then L.Move_prompt
  else
    match s.dialog with
    | Finished when not p.exp_told ->
        p.exp_told <- true;
        L.Exp (Some (Slot slot))
    | Finished when p.bag_left && not p.scene_told ->
        p.scene_told <- true;
        L.Evolving (Some (Slot slot))
    | Finished ->
        Input.press submit A;
        again ()
    | No_dialog when p.exp_told && list_ready s -> L.Back
    | No_dialog when s.bag.pocket = None ->
        p.bag_left <- p.exp_told;
        Input.wait submit Input.poll_ms;
        again ()
    | Printing | No_dialog ->
        Input.wait submit Input.poll_ms;
        again ()

let make ~read_screen ~submit ~now ~log ~slot : L.game_steps =
  let p = { exp_told = false; bag_left = false; scene_told = false } in
  let refuse what () =
    log
      ("A move to learn asked (" ^ what
     ^ "): turn on Skip Move Learning in the Options and run again.");
    false
  in
  {
    next =
      (fun () ->
        next ~read_screen ~submit ~now ~slot p (now () +. float_of_int look_ms));
    open_list = refuse "open the list";
    read_list = (fun () -> { offered = None; known = [] });
    forget = (fun _ -> refuse "forget a move" ());
    leave_list = refuse "leave the list";
    decline = refuse "decline";
    evolution =
      (fun ~cancel:_ ->
        if (read_screen ()).dialog = Finished then Input.press submit A;
        Ended);
    log;
  }
