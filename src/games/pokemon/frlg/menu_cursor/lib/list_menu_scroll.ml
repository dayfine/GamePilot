type window = { shown_rows : int; scroll_row : int }

let taps_to_reveal w k =
  if k < w.shown_rows then 0 else k - (w.shown_rows - 1) + w.scroll_row

let revealed_row w k = if k < w.shown_rows then k else w.shown_rows - 1
let taps_onto w k = k - taps_to_reveal w k
