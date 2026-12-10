module M = Menu_input
module F = Pokemon_engine.Failure

let ( let* ) = Result.bind

let read_moves ~log ~slot =
  Menu_step.result (fun () -> Summary_moves.read_known ~log ~slot)

let open_item ~log ~(moves : Tm_teach.moves) ~item =
  let name = Option.fold ~none:item ~some:snd (Tm_teach.item_move moves item) in
  match
    Menu_step.result (fun () ->
        Tm_case.open_case ();
        Tm_case.select name)
  with
  | Ok () -> Result.map (fun () -> true) (Menu_step.result Tm_case.use_selected)
  | Error { F.code = "not_in_case"; _ } ->
      Result.map (fun () -> false) (Menu_step.result (Tm_case.close ~log))
  | Error c -> Error c

let make ~log ~moves : Tm_teach.game_steps =
  {
    read_moves = read_moves ~log;
    open_item = open_item ~log ~moves;
    choose_member =
      (fun ~slot -> Menu_step.result (Rare_candy_steps.choose_party_slot ~slot));
    level_up =
      Rare_candy_steps.party_menu_game_steps ~back:Tm_case.shown ~log ();
    through_scene = (fun () -> Menu_step.result Tm_case.through_scene);
    close_case = (fun () -> Menu_step.result (Tm_case.close ~log));
    log;
  }

let tables () : Tm_teach.moves =
  {
    tm_names = Frlg_text.Tm_moves.names (Text_data.tm_moves ());
    move_names = Text_data.move_names ();
  }

let bad_item item =
  F.cause ~repeats:true "bad_args"
    ("teach_move: " ^ item ^ " teaches no move the text data names")

let teach ~log ~slot (t : Tm_teach.teach) =
  let* moves = Menu_step.result tables in
  let* move, _ =
    Option.to_result ~none:(bad_item t.item) (Tm_teach.item_move moves t.item)
  in
  let* probes = Tm_case.probes () in
  Effects.with_probes (Rare_candy_steps.probes @ probes) (fun () ->
      Tm_teach.run (make ~log ~moves) ~hm_moves:(Tm_teach.hm_moves moves) ~slot
        ~item:t.item ~move t.replacing)

let outcome_text = function
  | Tm_teach.Known -> "known already"
  | Learned -> "learned"

let handle ~log ~party ~options (_ : Pokemon_engine.Plan.event) args =
  let* t = Tm_teach.decode ~options args in
  let* slot = Party_roster.resolve !party t.member in
  log ("Teach: " ^ Tm_teach.describe t ^ ".");
  let* o = Effects.with_probes M.probes (fun () -> teach ~log ~slot t) in
  Ok (log ("Teach: " ^ t.item ^ " " ^ outcome_text o ^ "."))

let handlers ~log ~party ~options =
  [ ("teach_move", handle ~log ~party ~options) ]
