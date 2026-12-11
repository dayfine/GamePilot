(* Sv_actions.Trainer_battle in a double battle (Double_turn): the left
   battler's menu comes first each turn and the partner's follows at once.
   - a heal at the left battler's menu goes on the left battler (the Bag's
     party column untouched), and the partner's menu, whose left card still
     shows low HP until the turn plays, attacks instead of healing again;
   - with no heal rule, both battlers attack and the battle ends;
   - the partner takes its own [partner_moves], the left battler [moves];
   - once the game refuses the partner every one of its own slots, it takes
     the left battler's [moves], and the left battler's slots stay unstruck;
   - the partner fainted (Ryme's double in 10.03): on the send-in list, its
     cursor on the lead in battle, the first able member past the two on the
     field is sent in, and takes the partner's [partner_moves] (they belong to
     the partner's place, not to one Pokémon);
   - with a [move_schedule] the left battler's nth move takes entry n, the
     last past the end, a heal using no entry up; a scheduled slot the game
     refuses gives the turn back to [moves].

   Fakes: [run_scripted] handles [Effects] ([Submit], [Read], [Now], [Await],
   [Subscribe], [Unsubscribe]) with an in-memory double battle standing in for
   the live Switch daemon: action menu, move menu, target screen, Bag, Use box
   and party column, the send-in list (its rows and HP bars) and the
   overworld once both battlers have acted. *)

open OUnit2
open Matchers
open Sv_actions

let stats (r, g, b) sd : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sd; g = sd; b = sd } }

let yellow = stats (245.0, 205.0, 10.0) 5.0
let navy = stats (40.0, 62.0, 82.0) 2.0
let low_hp = stats (247.0, 153.0, 11.0) 2.0
let measured probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let menu prefix count selected =
  List.init count (fun i ->
      (Printf.sprintf "%s.%d" prefix i, if i = selected then yellow else navy))

let share on =
  Wire.Color_count { fraction = (if on then 1.0 else 0.0); mean = None }

let overworld =
  measured
    [
      ("sv.overworld_ball", Wire.Color_count { fraction = 0.135; mean = None });
    ]

(* The Bag with row 0 lit, and its Use box beside it when [box]. *)
let bag ~box =
  measured
    (("sv.battle_bag.header", stats (217.0, 99.0, 4.0) 3.0)
    :: List.concat
         (List.init 6 (fun i ->
              [
                (Printf.sprintf "sv.battle_bag.row%d" i, share (i = 0));
                (Printf.sprintf "sv.battle_bag.use%d" i, share (box && i = 0));
                (Printf.sprintf "sv.battle_bag.cancel%d" i, share (box && i = 0));
              ])))

let run_scripted ~on_submit ~current_frame f =
  let clock = ref 0. in
  let effc : type a.
      a Effect.t -> ((a, 'b) Effect.Deep.continuation -> 'b) option = function
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !clock)
    | Effects.Subscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | Effects.Unsubscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | Effects.Submit cmds ->
        Some
          (fun k ->
            clock := !clock +. 100.;
            on_submit cmds;
            Effect.Deep.continue k
              { Wire.batch_id = "1"; seq = 1; t_ms = !clock })
    | Effects.Read ->
        Some
          (fun k ->
            clock := !clock +. 10.;
            Effect.Deep.continue k (Some (current_frame ())))
    | Effects.Await (pred, _) ->
        Some
          (fun k ->
            let m = current_frame () in
            Effect.Deep.continue k
              (if pred m then Effects.Holds m else Effects.Timeout))
    | _ -> None
  in
  Effect.Deep.try_with f () { effc }

let first_button = function
  | [ Wire.Press { buttons = b :: _; _ } ] -> Some b
  | _ -> None

type outcome = {
  heals : (int * int) list;  (** (battler at the menu, party rows down) *)
  moves : (int * int) list;  (** (battler, move slot) of each move, in order *)
  sent_in : int list;  (** the send-in list's rows sent out, in order *)
  turned_down : int;  (** A pressed on a fainted row or one in battle *)
}

(* The send-in list after the partner fainted: rows [able] still battle, the
   rest fainted; the cursor starts on the lead (row 0). *)
let able_bar = stats (32.0, 222.0, 30.0) 3.0
let fainted_bar = stats (26.0, 48.0, 75.0) 1.0

let send_in_list ~able cursor =
  measured
    (menu "sv.battle_party_menu" 3 cursor
    @ List.init 3 (fun i ->
          ( Printf.sprintf "sv.battle_party_hp.%d" i,
            if List.mem i able then able_bar else fainted_bar )))

(* [turns] turns of a double: the left battler (0) then its partner (1)
   choose; the battle ends once the partner has, the last turn. The left card
   shows low HP all turn (a medicine heals when the turn plays). A move in
   [refuses] (battler, slot) keeps the move menu up, the game's refusal. With
   [partner_faints], the partner faints as the first turn plays and the game
   opens the send-in list over rows [able]; A on a row picks it, a second A
   sends it out (the game turns down a fainted row or one in battle). *)
let run_double ?(turns = 1) ?(refuses = []) ?(partner_faints = false)
    ?(able = [ 0; 2 ]) ?plan_moves ?move_schedule ?partner_moves heal =
  let state = ref `Menu and battler = ref 0 and cursor = ref 0 in
  let move_cursor = ref 0 and turns_left = ref turns in
  let downs = ref 0 and heals = ref [] and moves = ref [] in
  let list_cursor = ref 0 and picked = ref false and sent_in = ref [] in
  let faint_due = ref partner_faints and turned_down = ref 0 in
  let menu_of next =
    battler := next;
    cursor := 0;
    state := `Menu
  in
  let chose () =
    if !battler = 0 then menu_of 1
    else (
      decr turns_left;
      if !faint_due then (
        faint_due := false;
        list_cursor := 0;
        state := `Send_in)
      else if !turns_left > 0 then menu_of 0
      else state := `Over)
  in
  let on_list button =
    match button with
    | Some Wire.Down -> list_cursor := min 2 (!list_cursor + 1)
    | Some Wire.Up -> list_cursor := max 0 (!list_cursor - 1)
    | Some Wire.A when !list_cursor < 2 || not (List.mem !list_cursor able) ->
        incr turned_down
    | Some Wire.A when not !picked -> picked := true
    | Some Wire.A ->
        picked := false;
        sent_in := !list_cursor :: !sent_in;
        menu_of 0
    | _ -> ()
  in
  let refused () = List.mem (!battler, !move_cursor) refuses in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Send_in, button -> on_list button
    | `Menu, Some Wire.Down -> cursor := min 3 (!cursor + 1)
    | `Menu, Some Wire.Up -> cursor := max 0 (!cursor - 1)
    | `Menu, Some Wire.A when !cursor = 2 -> state := `Bag
    | `Menu, Some Wire.A ->
        move_cursor := 0;
        state := `Moves
    | `Moves, Some Wire.Down -> move_cursor := min 3 (!move_cursor + 1)
    | `Moves, Some Wire.Up -> move_cursor := max 0 (!move_cursor - 1)
    | `Moves, Some Wire.A when refused () -> ()
    | `Moves, Some Wire.A -> state := `Target
    | `Target, Some Wire.A ->
        moves := (!battler, !move_cursor) :: !moves;
        chose ()
    | `Bag, Some Wire.A -> state := `Use_box
    | `Use_box, Some Wire.A ->
        downs := 0;
        state := `Party
    | `Party, Some Wire.Down -> incr downs
    | `Party, Some Wire.A ->
        heals := (!battler, !downs) :: !heals;
        chose ()
    | (`Moves | `Bag | `Use_box | `Party), Some Wire.B -> state := `Menu
    | _ -> ()
  in
  let current_frame () =
    match !state with
    | `Menu ->
        measured
          (("sv.battle_hp_left", low_hp) :: menu "sv.battle_menu" 4 !cursor)
    | `Moves -> measured (menu "sv.battle_move_menu" 4 !move_cursor)
    | `Target | `Party -> measured []
    | `Bag -> bag ~box:false
    | `Use_box -> bag ~box:true
    | `Send_in -> send_in_list ~able !list_cursor
    | `Over -> overworld
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let res =
    run_scripted ~on_submit ~current_frame (fun () ->
        Trainer_battle.run ~double:true ~heal ?moves:plan_moves ?move_schedule
          ?partner_moves ~picture ~log:ignore ())
  in
  assert_that res
    (equal_to ~printer:(function Ok () -> "Ok" | Error e -> e) (Ok ()));
  {
    heals = List.rev !heals;
    moves = List.rev !moves;
    sent_in = List.rev !sent_in;
    turned_down = !turned_down;
  }

let ints l = String.concat ";" (List.map string_of_int l)

let pairs l =
  String.concat ";" (List.map (fun (a, b) -> Printf.sprintf "%d,%d" a b) l)

let test_heal_on_left_only _ =
  let o = run_double (Heal_policy.Heal_rule.of_max_uses 5) in
  assert_that o.heals (equal_to ~printer:pairs [ (0, 0) ]);
  assert_that o.moves (equal_to ~printer:pairs [ (1, 0) ])

let test_both_attack _ =
  let o = run_double [] in
  assert_that o.heals (equal_to ~printer:pairs []);
  assert_that o.moves (equal_to ~printer:pairs [ (0, 0); (1, 0) ])

(* The left battler takes the plan's [moves], the partner its own. *)
let test_partner_moves _ =
  let o = run_double ~plan_moves:[ 1; 0 ] ~partner_moves:[ 2 ] [] in
  assert_that o.moves (equal_to ~printer:pairs [ (0, 1); (1, 2) ])

(* Refused both its own slots in the first turn, the partner takes the left
   battler's first slot each turn; the left battler keeps its own. *)
let test_partner_refused_every_own_slot _ =
  let o =
    run_double ~turns:2
      ~refuses:[ (1, 2); (1, 3) ]
      ~plan_moves:[ 0; 1 ] ~partner_moves:[ 2; 3 ] []
  in
  assert_that o.moves
    (equal_to ~printer:pairs [ (0, 0); (1, 0); (0, 0); (1, 0) ])

(* Ryme's double: the partner faints in the first turn; the list's cursor is on
   the lead, the partner's row reads fainted, row 2 (Gardevoir) able. Row 2
   goes out with no A on a fainted row or the lead's, and in the second turn
   takes the partner's own slot. *)
let test_partner_faint_sends_in_first_able _ =
  let o =
    run_double ~turns:2 ~partner_faints:true ~plan_moves:[ 0 ]
      ~partner_moves:[ 3 ] []
  in
  assert_that o.sent_in (equal_to ~printer:ints [ 2 ]);
  assert_that o.turned_down (equal_to ~printer:string_of_int 0);
  assert_that o.moves
    (equal_to ~printer:pairs [ (0, 0); (1, 3); (0, 0); (1, 3) ])

let left_moves o =
  List.filter_map (fun (b, s) -> if b = 0 then Some s else None) o.moves

(* Ryme's [0; 0; 3]: Torch Song twice, then Snarl each turn after; the
   partner keeps its own slot. *)
let test_move_schedule _ =
  let o =
    run_double ~turns:4 ~plan_moves:[ 0; 3 ] ~move_schedule:[ 0; 0; 3 ]
      ~partner_moves:[ 1 ] []
  in
  assert_that (left_moves o) (equal_to ~printer:ints [ 0; 0; 3; 3 ]);
  assert_that
    (List.filter (fun (b, _) -> b = 1) o.moves)
    (equal_to ~printer:pairs [ (1, 1); (1, 1); (1, 1); (1, 1) ])

(* A heal at the left battler's menu uses no entry up: its two moves after
   the heal are still the schedule's first two. *)
let test_move_schedule_counts_moves _ =
  let o =
    run_double ~turns:3 ~plan_moves:[ 0; 3 ] ~move_schedule:[ 3; 0 ]
      (Heal_policy.Heal_rule.of_max_uses 1)
  in
  assert_that o.heals (equal_to ~printer:pairs [ (0, 0) ]);
  assert_that (left_moves o) (equal_to ~printer:ints [ 3; 0 ])

(* Snarl out of PP: the scheduled slot refused, the turn takes [moves]'s
   first, and the schedule's slot is not asked for again. *)
let test_move_schedule_refused _ =
  let o =
    run_double ~turns:3
      ~refuses:[ (0, 3) ]
      ~plan_moves:[ 0 ] ~move_schedule:[ 3 ] []
  in
  assert_that (left_moves o) (equal_to ~printer:ints [ 0; 0; 0 ])

let () =
  run_test_tt_main
    ("Sv_actions.Trainer_battle (double)"
    >::: [
           "a heal goes on the left battler; the partner attacks"
           >:: test_heal_on_left_only;
           "both battlers attack without heal rules" >:: test_both_attack;
           "the partner takes its own moves" >:: test_partner_moves;
           "refused every own slot, the partner takes the left battler's"
           >:: test_partner_refused_every_own_slot;
           "the partner fainted: the first able member goes out"
           >:: test_partner_faint_sends_in_first_able;
           "the left battler follows its move schedule" >:: test_move_schedule;
           "a heal uses no schedule entry up"
           >:: test_move_schedule_counts_moves;
           "a refused scheduled slot falls back to moves"
           >:: test_move_schedule_refused;
         ])
