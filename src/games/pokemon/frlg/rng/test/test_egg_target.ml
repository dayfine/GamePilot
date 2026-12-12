(* The soonest shiny egg against a brute-force oracle's vectors
   (fixtures/egg_target.txt: every held and pickup pair tried, with the
   fork's egg_held_at_state, held PID half, pickup PID half and
   shiny_type_from_pid), and against {!Egg_search.search}'s shiny hits. *)

open Frlg_rng

let records = Fixture_lines.read "fixtures/egg_target.txt"

let compatibility_of = function
  | "low" -> Egg_search.Low
  | "medium" -> Medium
  | "high" -> High
  | text -> failwith ("not a compatibility: " ^ text)

let range seeds low high =
  {
    Egg_search.seeds = Search_fixture.seeds seeds;
    min_advance = int_of_string low;
    max_advance = int_of_string high;
  }

let shiny_text = function
  | Pokemon_generation.Star -> "star"
  | Square -> "square"
  | Normal -> "normal"

let target_text = function
  | None -> "none"
  | Some (t : Egg_target.t) ->
      Printf.sprintf "%04x:%d/%04x:%d %08x %s" t.held.seed t.held.advance
        t.pickup.seed t.pickup.advance t.pid (shiny_text t.shiny)

let target = function
  | [ compat; tsv; hs; hmin; hmax; ps; pmin; pmax ] ->
      Egg_target.find (compatibility_of compat)
        ~tid_xor_sid:(Fixture_lines.hex tsv) ~held:(range hs hmin hmax)
        ~pickup:(range ps pmin pmax)
      |> target_text
  | _ -> failwith "target: compat tsv held min max pickup min max"

(* The same pair from Egg_search.search: of every shiny hit (star and
   square, any method), the least total, then held, advances. *)
let any_ivs = "0-31 0-31 0-31 0-31 0-31 0-31"

let parents_31 =
  let v = 31 in
  {
    Pokemon_generation.hp = v;
    attack = v;
    defense = v;
    spatk = v;
    spdef = v;
    speed = v;
  }

let shiny_hits compat ~tsv ~held ~pickup shiny =
  let filter =
    Printf.sprintf "any 25 2 2 %d %s 126 %04x" shiny any_ivs tsv
    |> String.split_on_char ' '
  in
  let filters, trainer = Search_fixture.filters filter in
  Egg_search.search filters trainer compat
    { parent_a = parents_31; parent_b = parents_31 }
    ~held ~pickup

let key (held : Rng_state.t) (pickup : Rng_state.t) =
  Printf.sprintf "%d %d" (held.advance + pickup.advance) held.advance

let searched compat ~tsv ~held ~pickup =
  shiny_hits compat ~tsv ~held ~pickup 1
  @ shiny_hits compat ~tsv ~held ~pickup 2
  |> List.map (fun { Egg_search.held; pickup } ->
         (held.advance + pickup.advance, key held pickup))
  |> List.sort compare
  |> function
  | [] -> "none"
  | (_, k) :: _ -> k

let found compat ~tsv ~held ~pickup =
  match Egg_target.find compat ~tid_xor_sid:tsv ~held ~pickup with
  | None -> "none"
  | Some t -> key t.held t.pickup

(* Windows round each fixture answer at seed 0, TID ^ SID e408: small
   enough for the pairwise search. *)
let windows = [ (Egg_search.High, 29, 118); (Medium, 29, 118); (Low, 210, 276) ]

let compat_name = function
  | Egg_search.Low -> "low"
  | Medium -> "medium"
  | High -> "high"

let window_case (compat, held_at, pickup_at) =
  let around a =
    range "0000" (string_of_int (a - 15)) (string_of_int (a + 15))
  in
  let held = around held_at and pickup = around pickup_at and tsv = 0xe408 in
  let expected = searched compat ~tsv ~held ~pickup
  and actual = found compat ~tsv ~held ~pickup in
  Table_test.report
    (Printf.sprintf "search agrees (%s) at held %d, pickup %d"
       (compat_name compat) held_at pickup_at)
    (if expected = actual then Ok ()
     else Error (Printf.sprintf "search %s, find %s" expected actual))

let () =
  Fixture_lines.check_op records "target" target;
  List.iter window_case windows;
  Table_test.finish ()
