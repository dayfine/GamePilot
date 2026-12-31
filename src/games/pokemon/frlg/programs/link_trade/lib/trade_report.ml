module W = Wire.Watch

type slot_state = {
  mutable page : Watch_report.t option;
  mutable last_step : string option;
  mutable failed : bool;
}

type t = {
  log : string -> unit;
  steps : string list;
  slots : (string * slot_state) list;
      (** Each touched by its own slot's session only. *)
  failure : (string * string) option Atomic.t;
}

let watch_name = "frlg.link_trade"
let watch_mode = "testing"
let trade_id n = Printf.sprintf "trade_%d" n

let step_ids ~stop_at_desk ~save_at_desk ~trades =
  let desk =
    [ "up"; "desk" ] @ if save_at_desk then [ "save_at_desk" ] else []
  in
  if stop_at_desk then desk
  else
    desk @ [ "link"; "seat" ]
    @ List.init trades (fun i -> trade_id (i + 1))
    @ [ "stand_up"; "leave"; "door"; "save" ]

let make ~log ~slots steps =
  {
    log;
    steps;
    slots =
      List.map
        (fun slot -> (slot, { page = None; last_step = None; failed = false }))
        slots;
    failure = Atomic.make None;
  }

let failure t = Atomic.get t.failure
let slot_state t slot = List.assoc_opt slot t.slots

(* The slot's page, shown at its first use; [None] for an unknown slot. *)
let page t slot =
  match slot_state t slot with
  | None -> None
  | Some { page = Some page; _ } -> Some page
  | Some st ->
      let page = Watch_report.create ~checkpoint:watch_name t.steps in
      Watch_report.start_run page ~mode:watch_mode;
      st.page <- Some page;
      st.page

let log t ~slot line =
  Watch_report.log t.log (Printf.sprintf "[%s] %s" slot line)

let set t ~slot id state detail =
  match (page t slot, List.find_index (String.equal id) t.steps) with
  | Some page, Some i -> Watch_report.set page i state detail
  | _ -> ()

let end_run t ~slot ~passed =
  Option.iter (Watch_report.end_run ~passed) (page t slot)

let start t ~slot id =
  Option.iter (fun st -> st.last_step <- Some id) (slot_state t slot);
  set t ~slot id W.Current "";
  log t ~slot ("[Step] " ^ id)

let failed t ~slot id why =
  Option.iter (fun st -> st.failed <- true) (slot_state t slot);
  ignore (Atomic.compare_and_set t.failure None (Some (slot, id)));
  set t ~slot id W.Failed why;
  log t ~slot (Printf.sprintf "[Step] %s failed: %s" id why);
  end_run t ~slot ~passed:false

let fail_slot t ~slot why =
  match slot_state t slot with
  | Some { failed = true; _ } -> ()
  | Some { last_step; _ } ->
      let id = Option.value last_step ~default:"run" in
      failed t ~slot id why
  | None ->
      ignore (Atomic.compare_and_set t.failure None (Some (slot, "run")));
      log t ~slot (Printf.sprintf "[Step] run failed: %s" why)

let is_last t id = List.nth_opt (List.rev t.steps) 0 = Some id

let finished t ~slot id =
  set t ~slot id W.Done "";
  if is_last t id then end_run t ~slot ~passed:true

let on_error t ~slot id result =
  Result.iter_error (failed t ~slot id) result;
  result

let ended t ~slot id result =
  Result.iter (fun _ -> finished t ~slot id) result;
  on_error t ~slot id result

let step t ~slot id f =
  start t ~slot id;
  ended t ~slot id (f ())

let picked t ~slot n party_slot select =
  start t ~slot (trade_id n);
  log t ~slot (Printf.sprintf "[Trade] %d: party slot %d" n party_slot);
  on_error t ~slot (trade_id n) (select party_slot)

let traded t ~slot n result =
  Result.iter
    (fun _ -> log t ~slot (Printf.sprintf "[Trade] %d: done" n))
    result;
  ended t ~slot (trade_id n) result

let game_steps t ~slot (steps : Link_trade.game_steps) : Link_trade.game_steps =
  let trade = ref 0 in
  let reported id f () = step t ~slot id f in
  let select_party_slot party_slot =
    incr trade;
    picked t ~slot !trade party_slot steps.select_party_slot
  in
  let confirm_trade () =
    on_error t ~slot (trade_id !trade) (steps.confirm_trade ())
  in
  let wait_trade_and_evolution ~allow_evolution =
    traded t ~slot !trade (steps.wait_trade_and_evolution ~allow_evolution)
  in
  {
    steps with
    enter_desk = reported "link" steps.enter_desk;
    seat_at_table = reported "seat" steps.seat_at_table;
    select_party_slot;
    confirm_trade;
    wait_trade_and_evolution;
    exit_trade_table = reported "stand_up" steps.exit_trade_table;
    leave_trade_center = reported "leave" steps.leave_trade_center;
  }
