(* Whole walks led by legs (Sv_dodging.Leg_way) in the simulated overworld: down to a
   river along a rock wall, across it, past a tree and to the huts. No place is
   told: only what each picture shows. *)
open OUnit2
open Matchers
open Led_by_legs
open Walked_in_sim

(* {1 The land}: a river from y = 14 to y = 18, the rest grass, bare rock where
   the walk sets off. *)

let river_mouth : Plane.vec = { x = 12.; y = 16. }
let tree : Plane.vec = { x = 16.; y = 27. }
let huts : Plane.vec = { x = 9.; y = 45. }

let ground_at (at : Plane.vec) : Legs.ground =
  if Plane.norm at < 2. || (at.y > 14. && at.y < 18.) then Bare else Grass

(* The huts show past the tree only. *)
let huts_show (at : Plane.vec) = at.y > 26.

let legs =
  route ~landmarks:[ "tree"; "huts" ]
    [
      leg "down to the river" ~go:(To_the Right) ~left:River ~right:Wall
        (On_ground { ground = Bare; after = Some Grass });
      leg "across the river" (On_ground { ground = Grass; after = Some Bare });
      leg "past the tree"
        ~toward:(Pass { landmark = "tree"; on = Right })
        (Passed "tree");
      leg "to the huts" ~go:(To_the Left) ~toward:(To "huts") (Scene Dialog);
    ]

(* {1 What a picture shows} *)

(* The camera sees this far to either side. *)
let half_view_deg = 37.

(* Taken from here: degrees right of the camera, if that is in view. *)
let seen (from : Sv_motion.Goal_walk.pose) (at : Plane.vec) =
  let heading = Plane.heading_of { x = at.x -. from.x; y = at.y -. from.y } in
  let aside = Sv_rules.Goal_route.wrap (heading -. from.heading) in
  if Float.abs aside < half_view_deg then Some aside else None

let sight landmark ~half_width (from : Sv_motion.Goal_walk.pose) at =
  let far = Plane.distance { x = from.x; y = from.y } at in
  let half = Plane.degrees (Float.atan2 half_width far) in
  Option.map
    (fun aside : Shown.sight ->
      { landmark; left = aside -. half; right = aside +. half })
    (seen from at)

(* The wall on the right ends 15 degrees right of where the river is, which shows as
   far to the left: the way between them leads to it. *)
let picture_from (at : Sv_motion.Goal_walk.pose) ~at_ms estimate : Shown.t =
  let camera = (Estimate.at estimate ~t_ms:at_ms).heading in
  let here : Plane.vec = { x = at.x; y = at.y } in
  let river = if here.y < 14. then seen at river_mouth else None in
  let turned = Option.map (fun aside -> camera +. aside) in
  let sights =
    List.filter_map Fun.id
      [
        sight "tree" ~half_width:0.5 at tree;
        (if huts_show here then sight "huts" ~half_width:2. at huts else None);
      ]
  in
  let by_camera (s : Shown.sight) =
    { s with left = camera +. s.left; right = camera +. s.right }
  in
  {
    at_ms;
    camera;
    ground = Some (ground_at here);
    sights = List.map by_camera sights;
    walls =
      { on_left = None; on_right = turned (Option.map (( +. ) 15.) river) };
    riverbed = turned (Option.map (fun aside -> aside -. 15.) river);
    grass_beyond = None;
    near = None;
    gained = None;
  }

(* {1 The walks} *)

let near_the_huts walk = Plane.distance walk.world.player huts < 2.5

(* A picture is asked about each .1 s, .3 s after it was taken. *)
let walked ?battle_at ?(asked = ignore) () =
  let t = lead ~asked legs in
  let reads walk _ t_ms =
    let at_ms = t_ms -. 300. in
    match List.assoc_opt at_ms walk.track with
    | Some at -> t.shown := Some (picture_from at ~at_ms)
    | None -> ()
  in
  let world = World.make ~speed:1.05 [] in
  walked ?battle_at ~ended:near_the_huts world ~opening:(opening legs) ~reads t

let seconds walk =
  match walk.track with
  | (t_ms, _) :: _ -> t_ms /. 1_000.
  | [] -> assert_failure "a walk has a track"

(* Where it crossed this far up. *)
let crossed walk y =
  List.find_map
    (fun (_, (p : Sv_motion.Goal_walk.pose)) ->
      if p.y <= y then Some p.x else None)
    walk.track

let the_whole_walk _ =
  let walk = walked () in
  assert_that (crossed walk 14.)
    (is_some_and
       (all_of [ gt (module Float_ord) 9.; lt (module Float_ord) 13. ]));
  assert_that (crossed walk tree.y) (is_some_and (lt (module Float_ord) tree.x));
  assert_that (seconds walk) (lt (module Float_ord) 60.)

(* Fought on each leg in turn, set down beside and behind where it was. *)
let with_a_battle (battle_at, on_leg) _ =
  let asked = ref [] in
  let walk =
    walked ~battle_at
      ~asked:(fun (leg : Legs.leg) -> asked := leg.name :: !asked)
      ()
  in
  assert_that
    (List.nth_opt (List.rev !asked) (battle_at - 1))
    (is_some_and (equal_to ~printer:Fun.id on_leg));
  assert_that (seconds walk) (lt (module Float_ord) 80.)

let () =
  run_test_tt_main
    ("leg way walks"
    >::: ("a whole walk" >:: the_whole_walk)
         :: List.map
              (fun (n, leg) ->
                Printf.sprintf "with a battle %s" leg >:: with_a_battle (n, leg))
              [
                (80, "down to the river");
                (220, "across the river");
                (270, "past the tree");
                (380, "to the huts");
              ])
