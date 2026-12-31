(* A console in a link trade, for the live steps' tests: each phase shows a
   real frame of the console session of 2026-12-20 (the readers' link_trade
   fixture), and presses move it on as they did on the console. The trade
   screen's cursor on slots no frame shows is the slot 1 frame with the name
   bars' colors swapped. *)

module TC = Frlg_readers.Trade_center
module LT = Frlg_link_trade.Link_trade

let fixture = "../../../readers/test/fixtures/link_trade.switch.probes.jsonl"
let frames = lazy (Image_probe_fixtures.read_image_probes fixture)

let frame tag =
  match List.assoc_opt tag (Lazy.force frames) with
  | Some probes -> probes
  | None -> failwith ("no fixture frame " ^ tag)

let chosen_bar =
  List.assoc (TC.slot_probe_id 1)
    (frame "trade-center/table-slot1__table-slot1-b.png")

let plain_bar =
  List.assoc (TC.slot_probe_id 2)
    (frame "trade-center/table-slot3__table-slot3-b.png")

let table_on slot =
  List.map
    (fun (id, v) ->
      if List.mem id (List.init 6 (fun i -> TC.slot_probe_id (i + 1))) then
        (id, if id = TC.slot_probe_id slot then chosen_bar else plain_bar)
      else (id, v))
    (frame "trade-center/table-slot1__table-slot1-b.png")

type phase =
  | At_desk
  | Talk
  | Desk_menu
  | Desk_yes_no of int  (** The trade's, the save's, the overwrite's. *)
  | Leader_text
  | Group of bool  (** On BECOME LEADER. *)
  | Leader_wait of int
  | Accept
  | Join_list
  | Awaiting of int
  | Fade_in of int
  | Room of (int * int)  (** The tile stood on: column, row. *)
  | Seated of int
  | Table of TC.cursor option  (** On the player's grid or CANCEL. *)
  | Partner of int  (** On the partner's grid, at pret's position 6-11. *)
  | Action of bool  (** On TRADE. *)
  | Confirm of int
  | Anim of int * string list
  | Cancel_confirm
  | Leaving of (int * int)  (** The left's player, up from its chair. *)
  | Chair of int  (** The right's, seated until the link ends. *)
  | Terminate of bool  (** On YES. *)
  | Terminating
  | Escorted of int
  | Upstairs

type t = {
  role : LT.role;
  mutable phase : phase;
  mutable seq : int;
  mutable t_ms : float;
  mutable offered : int list;
  mutable evo_b_pressed : bool;
  mutable picked : int;  (** The slot A was last pressed on. *)
  evolve : bool;
  partner_party : int;
  leave_on_no : bool;  (** The leave question opens on NO. *)
  drops : int list;  (** The room's presses that do nothing, counted from 0. *)
  mutable presses : int;  (** In the room so far. *)
  mutable plans : Wire.Watch.plan list;  (** Shown, latest first. *)
  mutable logged : string list;  (** On the page, latest first. *)
  mutable runs : Wire.Watch_run.t list;  (** Watch run updates, latest first. *)
}

let make ?(drops = []) ?(partner_party = 6) ?(leave_on_no = false) ~role ~evolve
    () =
  {
    role;
    phase = At_desk;
    seq = 0;
    t_ms = 0.;
    offered = [];
    evo_b_pressed = false;
    picked = 1;
    evolve;
    partner_party;
    leave_on_no;
    drops;
    presses = 0;
    plans = [];
    logged = [];
    runs = [];
  }

let yes_no_frames =
  [|
    "cable-club/other__trade-yes-no-a.png";
    "cable-club/other__save-yes-no-a.png";
    "cable-club/other__overwrite-yes-no-a.png";
  |]

let probes_of = function
  | At_desk | Upstairs -> frame "cable-club/other__upstairs-a.png"
  | Talk -> frame "cable-club/other__talk-arrow-a.png"
  | Desk_menu -> frame "cable-club/desk__desk-menu-a.png"
  | Desk_yes_no i -> frame yes_no_frames.(i)
  | Leader_text -> frame "cable-club/other__leader-arrow-a.png"
  | Group _ -> frame "cable-club/group__group-menu-a.png"
  | Leader_wait _ -> frame "cable-club/link__leader-waiting-b.png"
  | Accept -> frame "cable-club/link__accept-yes-no-b.png"
  | Join_list -> frame "cable-club/link__join-list-a.png"
  | Awaiting _ -> frame "cable-club/link__join-awaiting-a.png"
  | Fade_in _ -> frame "trade-center/fade__fade-a-black.png"
  | Room _ | Leaving _ | Chair _ -> frame "cable-club/other__room-b.png"
  | Seated _ -> frame "trade-center/dialog__dialog-b-please-wait.png"
  | Table (Some (TC.Slot s)) -> table_on s
  | Table (Some TC.Cancel) ->
      frame "trade-center/table-cancel__table-cancel-a.png"
  | Table None | Partner _ ->
      frame "trade-center/table-none__dialog-a-waiting-friend.png"
  | Action _ -> frame "trade-center/action__action-summary-b.png"
  | Confirm _ | Cancel_confirm ->
      frame "trade-center/confirm__confirm-yes-b.png"
  | Anim (_, f :: _) -> frame f
  | Anim (_, []) -> frame "trade-center/fade__fade-a-black.png"
  | Terminate true -> frame "cable-club/other__terminate-yes-no-b.png"
  | Terminate false -> frame "cable-club/other__terminate-on-no-b.jpg"
  | Terminating -> frame "cable-club/other__terminating-arrow-b.png"
  | Escorted _ -> frame "cable-club/other__escorted-b.png"

let anim_frames evolve =
  [
    "trade-center/fade__fade-a-black.png";
    "trade-center/other__other-a-gba-link.png";
    "trade-center/evolution__other-a-sent-over.png";
  ]
  @
  if evolve then
    [
      "trade-center/evolution__evolution-a-evolving.png";
      "trade-center/scene__evolution-a-congrats.png";
    ]
  else []

(* Frames that move on by themselves; the others wait for A. *)
let passive f =
  f = "trade-center/fade__fade-a-black.png"
  || f = "trade-center/other__other-a-gba-link.png"

(* The Trade Center (pret CableClub_TradeCenter): in at the door in row 8, the
   table over columns 5 and 6 of row 5, a chair on each side of it. One press
   is one step. *)
let door_tile = function LT.Left -> (5, 8) | LT.Right -> (6, 8)
let chair = function LT.Left -> (4, 5) | LT.Right -> (7, 5)
let table_tile (x, y) = y = 5 && (x = 5 || x = 6)
let on_door_step (x, y) = y = 8 && (x = 5 || x = 6)

(* Row 8 is wall but for the door's step. *)
let blocked tile = table_tile tile || (snd tile >= 8 && not (on_door_step tile))

let step_from (x, y) (btn : Wire.button) =
  let next =
    match btn with
    | Up -> (x, y - 1)
    | Down -> (x, y + 1)
    | Left -> (x - 1, y)
    | Right -> (x + 1, y)
    | _ -> (x, y)
  in
  if blocked next then (x, y) else next

let tap sim tile btn =
  let nth = sim.presses in
  sim.presses <- nth + 1;
  if List.mem nth sim.drops then tile else step_from tile btn

let press_room sim tile btn =
  let tile = tap sim tile btn in
  if tile = chair sim.role then Seated 0 else Room tile

let after_trades sim =
  match sim.role with LT.Left -> Leaving (chair LT.Left) | Right -> Chair 0

let after_anim slot rest =
  match rest with [] -> Table (Some (TC.Slot slot)) | _ -> Anim (slot, rest)

let cancel_position = 12
let first_partner = 6

(* pret trade.c, sCursorMoveDestinations: the partner's grid (6-11) and CANCEL
   (12); the first position that holds a Pokemon is taken. *)
let partner_moves position (btn : Wire.button) =
  match (position, btn) with
  | 6, Up -> [ 10; 8; 12 ]
  | 6, Down -> [ 8; 10; 12 ]
  | 6, Right -> [ 7; 0 ]
  | 7, Up -> [ 12 ]
  | 7, Down -> [ 9; 12 ]
  | 7, Left -> [ 6 ]
  | 7, Right -> [ 0 ]
  | 8, Up -> [ 6 ]
  | 8, Down -> [ 10; 6 ]
  | 8, Right -> [ 9; 7 ]
  | 9, Up -> [ 7 ]
  | 9, Down -> [ 11; 12 ]
  | 9, Left -> [ 8 ]
  | 9, Right -> [ 2 ]
  | 10, Up -> [ 8 ]
  | 10, Down -> [ 6 ]
  | 10, Right -> [ 11; 9; 7 ]
  | 11, Up -> [ 9 ]
  | 11, Down -> [ 12 ]
  | 11, Left -> [ 10 ]
  | 11, Right -> [ 4 ]
  | _ -> []

let at_position position =
  if position = cancel_position then Table (Some TC.Cancel)
  else if position < first_partner then Table (Some (TC.Slot (position + 1)))
  else Partner position

let holds sim position =
  position = cancel_position || position < first_partner + sim.partner_party

let move_partner sim position btn =
  match List.find_opt (holds sim) (partner_moves position btn) with
  | Some next -> at_position next
  | None -> Partner position

(* RIGHT off the player's grid, on the partner's row or the nearest above. *)
let to_partner sim slot =
  let row_start = first_partner + slot - 2 in
  let rec nearest p =
    if holds sim p then Partner p
    else if holds sim (p + 1) && p > first_partner then Partner (p + 1)
    else nearest (p - 2)
  in
  nearest row_start

let move_grid sim cur (btn : Wire.button) =
  match (cur, btn) with
  | Some (TC.Slot s), Right when s mod 2 = 1 -> Table (Some (TC.Slot (s + 1)))
  | Some (TC.Slot s), Right -> to_partner sim s
  | Some (TC.Slot s), Left when s mod 2 = 0 -> Table (Some (TC.Slot (s - 1)))
  | Some (TC.Slot s), Down when s <= 4 -> Table (Some (TC.Slot (s + 2)))
  | Some (TC.Slot s), Up when s >= 3 -> Table (Some (TC.Slot (s - 2)))
  | _ -> Table cur

let press_desk sim (btn : Wire.button) =
  match (sim.phase, btn) with
  | At_desk, A -> Some Talk
  | Talk, A -> Some Desk_menu
  | Desk_menu, A -> Some (Desk_yes_no 0)
  | Desk_yes_no 2, A -> Some Leader_text
  | Desk_yes_no i, A -> Some (Desk_yes_no (i + 1))
  | Leader_text, A -> Some (Group false)
  | Group _, Down -> Some (Group true)
  | Group true, A -> Some (Leader_wait 0)
  | Group false, A -> Some Join_list
  | Accept, A -> Some (Fade_in 0)
  | Join_list, A -> Some (Awaiting 0)
  | Room tile, (Up | Down | Left | Right) -> Some (press_room sim tile btn)
  | _ -> None

let press_table sim (btn : Wire.button) =
  match (sim.phase, btn) with
  | Table cur, (Up | Down | Left | Right) -> Some (move_grid sim cur btn)
  | Partner p, (Up | Down | Left | Right) -> Some (move_partner sim p btn)
  | Table (Some (TC.Slot s)), A ->
      sim.picked <- s;
      Some (Action false)
  | Table (Some TC.Cancel), A -> Some Cancel_confirm
  | Action _, Down -> Some (Action true)
  | Action true, A ->
      sim.offered <- sim.picked :: sim.offered;
      Some (Confirm sim.picked)
  | Confirm s, A -> Some (Anim (s, anim_frames sim.evolve))
  | Anim (slot, f :: _), B
    when f = "trade-center/evolution__evolution-a-evolving.png" ->
      sim.evo_b_pressed <- true;
      Some (Table (Some (TC.Slot slot)))
  | Anim (slot, f :: rest), (A | B) when not (passive f) ->
      Some (after_anim slot rest)
  | Cancel_confirm, A -> Some (after_trades sim)
  | Leaving tile, (Up | Down | Left | Right) ->
      Some (Leaving (tap sim tile btn))
  | Terminate _, Up -> Some (Terminate true)
  | Terminate true, A -> Some Terminating
  | Terminate false, A -> Some (after_trades sim)
  | Terminating, A -> Some (Escorted 0)
  | _ -> None

let press sim btn =
  match press_desk sim btn with
  | Some p -> sim.phase <- p
  | None -> (
      match press_table sim btn with Some p -> sim.phase <- p | None -> ())

let tick sim =
  sim.phase <-
    (match sim.phase with
    | Leader_wait n when n >= 3 -> Accept
    | Leader_wait n -> Leader_wait (n + 1)
    | Awaiting n when n >= 3 -> Fade_in 0
    | Awaiting n -> Awaiting (n + 1)
    | Fade_in n when n >= 2 -> Room (door_tile sim.role)
    | Fade_in n -> Fade_in (n + 1)
    | Seated n when n >= 3 -> Table (Some (TC.Slot 1))
    | Seated n -> Seated (n + 1)
    | Anim (slot, f :: rest) when passive f -> after_anim slot rest
    | Leaving tile when on_door_step tile -> Terminate (not sim.leave_on_no)
    | Chair n when n >= 5 -> Terminating
    | Chair n -> Chair (n + 1)
    | Escorted n when n >= 2 -> Upstairs
    | Escorted n -> Escorted (n + 1)
    | p -> p)

let advance sim =
  sim.seq <- sim.seq + 1;
  sim.t_ms <- sim.t_ms +. 16.

let current sim : Effects.measurements =
  { seq = sim.seq; t_ms = sim.t_ms; probes = probes_of sim.phase }

let buttons cmds =
  List.concat_map
    (function Wire.Press { buttons; _ } -> buttons | Wire.Wait _ -> [])
    cmds

let await sim pred timeout_ms =
  let rec go left =
    tick sim;
    advance sim;
    let m = current sim in
    if pred m then Effects.Holds m
    else if left <= 0 then Effects.Timeout
    else go (left - 1)
  in
  go (max 1 (timeout_ms / 16))

let run sim f =
  Effect.Deep.match_with f ()
    {
      retc = Fun.id;
      exnc = raise;
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let answer (v : a) =
            Some
              (fun (k : (a, _) Effect.Deep.continuation) ->
                Effect.Deep.continue k v)
          in
          match eff with
          | Effects.Subscribe probes ->
              answer (List.map (fun (p : Wire.probe_spec) -> p.id) probes)
          | Effects.Unsubscribe ids -> answer ids
          | Effects.Now -> answer sim.t_ms
          | Effects.Read -> answer (Some (current sim))
          | Effects.Renew_lease _ -> answer ()
          | Effects.Show_plan plan -> answer (sim.plans <- plan :: sim.plans)
          | Effects.Show_log line -> answer (sim.logged <- line :: sim.logged)
          | Effects.Show_run run -> answer (sim.runs <- run :: sim.runs)
          | Effects.Submit cmds ->
              List.iter (press sim) (buttons cmds);
              advance sim;
              answer
                {
                  Wire.batch_id = string_of_int sim.seq;
                  seq = sim.seq;
                  t_ms = sim.t_ms;
                }
          | Effects.Await (pred, timeout_ms) ->
              answer (await sim pred timeout_ms)
          | _ -> None);
    }
