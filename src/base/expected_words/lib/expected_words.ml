let characters text =
  Strings.Utf8.chars (String.lowercase_ascii text)
  |> List.filter (fun c -> String.trim c <> "")
  |> Array.of_list

(* The fewest substitutions, insertions and deletions that turn [word] into some
   stretch of [text]: the edit distance with a free start (a first row of
   zeros) and a free end (the least of the last row). *)
let wrong_characters word text =
  let next_row row i =
    let next = Array.make (Array.length row) (i + 1) in
    Array.iteri
      (fun j c ->
        let substituted = row.(j) + if c = word.(i) then 0 else 1 in
        next.(j + 1) <- min substituted (1 + min row.(j + 1) next.(j)))
      text;
    next
  in
  let first = Array.make (Array.length text + 1) 0 in
  List.init (Array.length word) Fun.id
  |> List.fold_left next_row first
  |> Array.fold_left min max_int

type 'a held = { value : 'a; length : int; wrong : int }

let most_wrong_share = 3

let held text (word, value) =
  let word = characters word in
  let length = Array.length word in
  let wrong = wrong_characters word text in
  if length > 0 && wrong * most_wrong_share <= length then
    Some { value; length; wrong }
  else None

(* Best first: the smaller share of wrong characters, then the longer word. *)
let by_fit a b =
  match compare (a.wrong * b.length) (b.wrong * a.length) with
  | 0 -> compare b.length a.length
  | order -> order

let find words text =
  match List.filter_map (held (characters text)) words |> List.sort by_fit with
  | [] -> None
  | best :: rest ->
      let rival other = by_fit best other = 0 && other.value <> best.value in
      if List.exists rival rest then None else Some best.value
