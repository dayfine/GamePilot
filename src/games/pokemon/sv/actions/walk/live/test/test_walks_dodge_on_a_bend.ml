(* A walk that asks its way along a route that bends, with a wild Pokémon on it:
   it dodges over several stretches and ends on the route. Played through the
   live race on a scripted daemon ({!Scripted_meadow}). *)

open OUnit2
open Matchers
open Scripted_meadow
module Source = Scripted_source

(* Straight on to the bend, then off to the right. *)
let bend = 6.
and bend_deg = 40.

let direction_at along =
  if along < bend then 0. else Sv_avoid.Overworld_camera.radians bend_deg

let on_the_route along : World.vec =
  let past = Float.max 0. (along -. bend) and a = direction_at along in
  { x = past *. sin a; y = Float.min bend along +. (past *. cos a) }

(* How far along it the player is, and how far off it. *)
let nearest_on_the_route p =
  let off along = World.distance (on_the_route along) p in
  List.init 300 (fun i -> 0.05 *. float_of_int i)
  |> List.fold_left (fun a b -> if off b < off a then b else a) 0.
  |> fun along -> (along, off along)

let way_to (a : World.vec) (b : World.vec) : Sv_rules.Walk_args.stick_move =
  let a = Float.atan2 (b.x -. a.x) (b.y -. a.y)
  and far = 1_000. *. World.distance a b in
  { (ahead (int_of_float far)) with x = sin a; y = cos a }

(* Every 0.7 s a stretch from where the player is onto the route 2 s on, then
   along it. [offs]: how far off it the player was at each, the last first. *)
let along_the_route m offs =
  let last_ms = ref Float.neg_infinity in
  fun (asked : Source.asked) : Source.answer ->
    if asked.t_ms -. !last_ms < 700. then Nothing_new
    else
      let along, off = nearest_on_the_route m.world.player in
      let onto = on_the_route (along +. 2.)
      and further = on_the_route (along +. 5.) in
      last_ms := asked.t_ms;
      offs := off :: !offs;
      let worked_out : Source.worked_out =
        { asked_ms = asked.t_ms; start_ms = asked.t_ms }
      in
      Run
        {
          moves = [ way_to m.world.player onto; way_to onto further ];
          worked_out;
        }

let a_dodge_over_several_stretches_ends_on_the_route _ =
  let m =
    make
      ~others:[ attacker () ]
      ~tilt:Sv_place.Walk_estimate.lowered_tilt
      (fun m -> if m.world.t_ms >= 11_000. then m.talk <- true)
  in
  let offs = ref [] in
  assert_that (asks_its_way m (along_the_route m offs) [ ahead 1_500 ]) is_ok;
  assert_that (let_go_ms m) is_empty;
  let taken_off = List.filter (fun off -> off > 0.1) !offs in
  assert_that (List.length taken_off) (ge (module Int_ord) 2);
  assert_that m.nearest (above 0.15);
  assert_that (fst (nearest_on_the_route m.world.player)) (above 10.);
  assert_that (List.nth_opt !offs 0) (is_some_and (below 0.1))

let () =
  run_test_tt_main
    ("walks dodge on a bend"
    >::: [
           "a dodge over several stretches ends on the route"
           >:: a_dodge_over_several_stretches_ends_on_the_route;
         ])
