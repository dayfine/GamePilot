type t =
  | Healer
  | Reviver
  | Netter
  | Netter_reserve
  | Decoy
  | Thief
  | Collector
  | Collector_reserve

type side = Front | Back
type place = { row : int; side : side }

let name = function
  | Healer -> "畢烏斯"
  | Reviver -> "席亞莎"
  | Netter -> "Kosmos"
  | Netter_reserve -> "海德妮"
  | Decoy -> "歐爾貝克"
  | Thief -> "克爾薩斯"
  | Collector -> "芬恩"
  | Collector_reserve -> "黛麗緹雅"

let home = function
  | Healer -> { row = 0; side = Front }
  | Reviver -> { row = 0; side = Back }
  | Netter -> { row = 1; side = Front }
  | Netter_reserve -> { row = 1; side = Back }
  | Decoy -> { row = 2; side = Front }
  | Thief -> { row = 2; side = Back }
  | Collector -> { row = 3; side = Front }
  | Collector_reserve -> { row = 3; side = Back }

let all =
  [
    Healer;
    Reviver;
    Netter;
    Netter_reserve;
    Decoy;
    Thief;
    Collector;
    Collector_reserve;
  ]

let places = List.map home all

let place_text { row; side } =
  Printf.sprintf "row %d %s" (row + 1)
    (match side with Front -> "front" | Back -> "back")
