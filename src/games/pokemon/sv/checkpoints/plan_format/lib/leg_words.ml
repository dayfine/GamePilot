open Sv_rules.Described_route
module F = Json_field

let ( let* ) = F.( let* )

type 'a words = (string * 'a) list

let sides = [ ("left", Left); ("right", Right) ]
let slopes = [ ("down", Down); ("up", Up) ]
let grounds = [ ("grass", Grass); ("bare", Bare) ]

let one_of ~where key words said =
  match List.assoc_opt said words with
  | Some meant -> Ok meant
  | None ->
      F.error "%s%s must be %s, not %S." where key
        (String.concat " or " (List.map fst words))
        said

let word ~where key words obj =
  let* said = F.string ~where key obj in
  one_of ~where key words said

let word_opt ~where key words obj =
  if F.has key obj then Result.map Option.some (word ~where key words obj)
  else Ok None
