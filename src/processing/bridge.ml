let datamap_to_csv (headers : string iarray) dm =
  let cols = Iarray.map (fun header -> Iarray.of_list (Model.M.Vmap.find header dm)) headers in
  let nrows = if Iarray.length cols = 0 then 0 else Iarray.length (Iarray.get cols 0) in
  let header_line = String.concat "," (Iarray.to_list headers) in
  let row_line r = 
    String.concat ","
      (Iarray.to_list (Iarray.map (fun col -> Model.Datum.to_string (Iarray.get col r)) cols))
  in
  String.concat "\n" (header_line :: List.init nrows row_line)
