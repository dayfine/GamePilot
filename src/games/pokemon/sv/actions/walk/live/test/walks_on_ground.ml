(* Many walks by legs over recorded ground, to compare two versions of the code:
   walks_on_ground.exe GROUND LEGS WALKS WILD RIGHT AHEAD HEADING [SEED]. The
   same arguments meet both with the same starts and Pokémon. *)

module Walk = Walk_on_ground

let usage =
  "walks_on_ground.exe GROUND LEGS WALKS WILD RIGHT AHEAD HEADING [SEED]"

let one ground route ~wild ~(start : Walk.start) seed =
  let rng = Random.State.make [| seed |] in
  let around spread = Random.State.float rng (2. *. spread) -. spread in
  let at = { start.at with y = start.at.y +. around 0.3 } in
  let start : Walk.start =
    { start with at; heading = start.heading +. around 10. }
  in
  let wild = Walk.wild_pokemon ground rng start wild in
  let w = Walk.walk ground route rng ~wild start in
  Printf.printf
    "%d: %s at %.1f, %.1f after %.0f s; %d battles, %d dodges, %d sharp\n%!"
    seed (Walk.ended_text w.ended) w.at.x w.at.y w.after_s
    (List.length w.battles) (List.length w.dodges) (Walk.sharp w);
  w

let summed walks =
  let each f =
    float_of_int (List.fold_left (fun n w -> n + f w) 0 walks)
    /. float_of_int (List.length walks)
  in
  Printf.printf "a walk: %.1f battles, %.1f dodges, %.1f sharp\n"
    (each (fun (w : Walk.t) -> List.length w.battles))
    (each (fun (w : Walk.t) -> List.length w.dodges))
    (each Walk.sharp);
  let ends = List.map (fun (w : Walk.t) -> Walk.ended_text w.ended) walks in
  List.iter
    (fun why ->
      Printf.printf "%s: %d\n" why
        (List.length (List.filter (String.equal why) ends)))
    (List.sort_uniq String.compare ends)

let run ground legs walks wild (start : Walk.start) seed =
  match
    Sv_plan_format.Route_legs_decode.route ~where:legs
      (Yojson.Safe.from_file legs)
  with
  | Error why -> prerr_endline why
  | Ok route ->
      let ground = Recorded_ground.read ground in
      summed
        (List.init walks (fun i -> one ground route ~wild ~start (seed + i)))

let () =
  match Array.to_list Sys.argv with
  | _ :: ground :: legs :: walks :: wild :: x :: y :: heading :: seed ->
      let start : Walk.start =
        {
          at = { x = float_of_string x; y = float_of_string y };
          heading = float_of_string heading;
          way_before = 0.;
        }
      in
      run ground legs (int_of_string walks) (int_of_string wild) start
        (match seed with [ s ] -> int_of_string s | _ -> 1)
  | _ -> prerr_endline usage
