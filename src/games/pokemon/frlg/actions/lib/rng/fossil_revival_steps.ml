module D = Grid_geometry.Direction
module L = Room_legs
module M = Menu_input

(* pret's layout: the mat at (7, 9), the desk at (12, 3), column 10 open from
   row 2 to row 9, row 9 open end to end. *)
let to_doctor_legs = [ L.leg D.East 3; L.leg D.North 6; L.leg D.East 1 ]

(* A step into a wall takes a tap and no step, so wherever along row 3 the
   player stands, the walls line it up. Enough taps to reach the wall from the
   farthest start: west from x = 11 to x = 1, south from row 3 to row 9, each
   with a tap to spare. *)
let to_west_wall = 11

let back_to_mat_legs =
  [ L.leg D.West to_west_wall; L.leg D.South 7; L.leg D.East 6 ]

let out_of_door = L.leg ~warp:Fade D.South 1
let into_door = L.leg ~warp:Fade D.North 1
let door_legs = [ out_of_door; into_door ]
let door_exit_ms = 600

(* Back on the room's mat, the D-pad is not read for a while after the fade:
   a turn tap sent sooner is lost, the leg's first step only turns, and the
   walk to the doctor ends a tile short of him. *)
let door_entry_ms = 1000
let doctor_answer_ms = 1500
let doctor_page_ms = 4000
let pages_to_list = 3
let list_wait_ms = 1500
let walk ~log facing legs = List.iter (L.walk_leg ~log facing) legs

(* The hall's door walks the player a tile south after its fade (pret:
   Task_ExitNonAnimDoor): the D-pad waits for it. *)
let door_round_trip ~log facing () =
  L.walk_leg ~log facing out_of_door;
  ignore (Effects.submit [ Wire.Wait { wait_ms = door_exit_ms } ]);
  L.walk_leg ~log facing into_door;
  ignore (Effects.submit [ Wire.Wait { wait_ms = door_entry_ms } ])

(* His first page ends in the arrow for more; the machine's one page, north of
   the player when he is away, has none. *)
let talks_ahead ~log () =
  M.press Wire.A;
  match
    Effects.await ~timeout_ms:doctor_answer_ms Frlg_readers.Dialog.dialog_up
  with
  | Timeout -> false
  | Holds _ -> (
      match
        Effects.await ~timeout_ms:doctor_page_ms
          Frlg_readers.Dialog.advance_arrow
      with
      | Holds _ -> true
      | Timeout ->
          M.settle_back ~label:"not the doctor" ~log;
          false)

(* The walk ends facing east, to his desk (12, 3), which he wanders a tile
   around: he can also stand north or south of the player. No tap turns the
   player east first: already facing it, he would step onto the empty desk
   tile, away from those two. *)
let turned_sides = [ D.North; D.South ]

let doctor_talks ~log facing () =
  talks_ahead ~log ()
  || List.exists
       (fun side ->
         L.walk_leg ~log facing (L.leg side 0);
         talks_ahead ~log ())
       turned_sides

(* pret: the doctor's YES leads to more of his pages, which the settle B's. *)
let never_past_question (_ : Effects.measurements) = false

let hand_over ~log ~row =
  for _ = 1 to pages_to_list do
    ignore
      (M.await_screen ~code:"fossil_no_page" "the doctor's page"
         Frlg_readers.Dialog.advance_arrow);
    M.press Wire.A ~cooldown_ms:M.page_press_ms
  done;
  ignore (Effects.submit [ Wire.Wait { wait_ms = list_wait_ms } ]);
  M.taps Wire.Down row;
  M.press Wire.A ~cooldown_ms:M.page_press_ms;
  M.answer_yes ~code:"fossil_no_question" ~taken:never_past_question
    "the doctor's question";
  M.settle_back ~label:"fossil hand-over" ~log

let live_game_steps ~log : Fossil_revival.game_steps =
  let facing = ref D.North in
  {
    fossil_count = Bag_items.count ~log;
    door_round_trip = door_round_trip ~log facing;
    to_doctor = (fun () -> walk ~log facing to_doctor_legs);
    doctor_talks = doctor_talks ~log facing;
    hand_over = (fun ~row -> hand_over ~log ~row);
    back_to_mat = (fun () -> walk ~log facing back_to_mat_legs);
    log;
  }

let ( let* ) = Result.bind

let fossil_arg ~options args =
  let where = "revive_fossil: " in
  let* species, _ = Gift_targets.arg ~options ~where args in
  Option.to_result
    ~none:(Printf.sprintf "%s%s is revived from no fossil" where species)
    (Fossil_revival.fossil_of species)

let run_revival ~log fossil () =
  let end_ = Fossil_revival.run (live_game_steps ~log) ~fossil in
  Option.iter
    (fun code -> M.fail code ("fossil revival: " ^ fossil))
    (Fossil_revival.failure_code end_)

let revive_fossil ~log ~options (_ : Pokemon_engine.Plan.event) args =
  match fossil_arg ~options args with
  | Error e -> Error (Pokemon_engine.Failure.cause ~repeats:true "bad_args" e)
  | Ok fossil -> M.run (run_revival ~log fossil)

let handlers ~log ~options = [ ("revive_fossil", revive_fossil ~log ~options) ]
