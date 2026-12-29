type size = {
  narrowest : float;
  widest : float;
  shortest : float;
  tallest : float;
  least_area : float;
}

let brightest = 255

let params ~whiter_than size =
  let low = whiter_than + 1 in
  Ok
    {
      Wire.Blob_find.filters =
        [ { low = (low, low, low); high = (brightest, brightest, brightest) } ];
      min_area = size.least_area;
      max_area = None;
      min_size = Some (size.narrowest, size.shortest);
      max_size = Some (size.widest, size.tallest);
      margin = None;
      shape = None;
      masked = false;
      hsv = false;
      ground = None;
      ground_under = None;
      open_size = None;
    }

let probe ~picture ~id ~whiter_than size box =
  Switch.Find_probe.probe ~picture ~id box (params ~whiter_than size)

let read m id =
  List.map
    (fun (b : Wire.Blob_find.blob) -> (b.x, b.y))
    (Switch.Find_probe.read m id)
