open Home_dex_plan

let last_national = 1025
let capacity = Home_box.capacity

let place national : Home_box.place =
  {
    box = Dex_layout.odd_box national;
    slot = ((national - 1) mod capacity) + 1;
  }

let national (place : Home_box.place) =
  let number = ((place.box - 1) / 2 * capacity) + place.slot in
  let in_box = 1 <= place.slot && place.slot <= capacity in
  if place.box mod 2 = 1 && place.box >= 1 && in_box && number <= last_national
  then Some number
  else None

let slots box =
  List.filter (fun slot -> national { box; slot } <> None) Home_box.slot_numbers
