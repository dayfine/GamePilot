module E = Static_encounter

type verdict = Hit of int | Ambiguous of int list | No_match

let window searcher ~center ~radius ~accept =
  E.scan searcher
    ~min_advances:(max 0 (center - radius))
    ~max_advances:(center + radius) ~accept

let offsets searcher ~aimed ~radius observed =
  window searcher ~center:aimed ~radius ~accept:(fun p ->
      Rng_calibration.consistent_with p observed)
  |> List.map (fun (h : E.hit) -> h.advances - aimed)

let verdict searcher ~aimed ~radius observed =
  match offsets searcher ~aimed ~radius observed with
  | [] -> No_match
  | [ offset ] -> Hit offset
  | several -> Ambiguous several

let verdict_to_string ~aimed = function
  | Hit offset ->
      Printf.sprintf "aimed %d, got %d (%+d)" aimed (aimed + offset) offset
  | Ambiguous offsets ->
      let first = List.fold_left min max_int offsets
      and last = List.fold_left max min_int offsets in
      Printf.sprintf "aimed %d, got %s (%+d..%+d)" aimed
        (String.concat " or "
           (List.map (fun o -> string_of_int (aimed + o)) offsets))
        first last
  | No_match ->
      Printf.sprintf "aimed %d, no advance within the search fits" aimed

(* What the Summary shows of an advance's Pokémon. *)
let looks ~base_stats ~level (p : E.pokemon) =
  (p.nature, Rng_calibration.expected_stats p ~base_stats ~level)

let looks_by_advance searcher ~base_stats ~level ~radius advance =
  window searcher ~center:advance ~radius ~accept:(fun _ -> true)
  |> List.map (fun (h : E.hit) ->
         (h.advances, looks ~base_stats ~level h.pokemon))

let alike_run searcher ~base_stats ~level ~radius advance =
  let table = looks_by_advance searcher ~base_stats ~level ~radius advance in
  let own = List.assoc_opt advance table in
  let alike a = Option.is_some own && List.assoc_opt a table = own in
  let rec extend a step =
    if alike (a + step) then extend (a + step) step else a
  in
  (extend advance (-1), extend advance 1)

let distinct searcher ~base_stats ~level ~radius advance =
  let table = looks_by_advance searcher ~base_stats ~level ~radius advance in
  let own = List.assoc_opt advance table in
  List.for_all (fun (a, l) -> a = advance || Some l <> own) table
