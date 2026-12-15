let datamap_to_csv (headers : string iarray) dm =
  let cols = Iarray.map (fun header -> Model.M.Vmap.find header dm) headers in
  let nrows = if Iarray.length cols = 0 then 0 else Iarray.length (Iarray.get cols 0) in
  let header_line = String.concat "," (Iarray.to_list headers) in
  let row_line r = 
    String.concat ","
      (Iarray.to_list (Iarray.map (fun col -> Model.Datum.to_string (Iarray.get col r)) cols))
  in
  String.concat "\n" (header_line :: List.init nrows row_line)


let csvs_to_graph vertex_of_string vertex_path edge_path =
  (* Read the first column of the vertex CSV. *)
  let read_vertices path =
    match Processing.Csv.read_columns path with
    | Error msg -> Error msg
    | Ok (_, vertices :: _) ->
        Ok (
          List.filter_map (fun v ->
            if Processing.Cell.is_missing v then
              None
            else
              Some (vertex_of_string v)
          ) vertices
        )
    | Ok _ -> Error "Vertex CSV must contain at least one column"
  in

  (* Read the first two columns of the edge CSV. *)
  let read_edges path =
    match Processing.Csv.read_columns path with
    | Error msg -> Error msg
    | Ok (_, src :: dst :: _) ->
        if List.length src <> List.length dst then
          Error "Edge CSV columns have different lengths"
        else
          Ok (
            List.filter_map (fun (a, b) ->
              if Processing.Cell.is_missing a ||
                  Processing.Cell.is_missing b then
                None
              else
                Some (vertex_of_string a, vertex_of_string b)
            ) (List.combine src dst)
          )
    | Ok _ -> Error "Edge CSV must contain at least two columns"
  in

  (* Read both files and construct the graph. *)
  match read_vertices vertex_path with
  | Error msg -> Error msg
  | Ok vertices ->
      match read_edges edge_path with
      | Error msg -> Error msg
      | Ok edges ->
          let g = Model.M.G.create () in

          (* Add all explicitly listed vertices. *)
          List.iter (Model.M.G.add_vertex g) vertices;

          (* Add the directed edges. *)
          List.iter (fun (src, dst) ->

            (* Ensure both endpoints exist. *)
            if not (Model.M.G.mem_vertex g src) then
              Model.M.G.add_vertex g src;

            if not (Model.M.G.mem_vertex g dst) then
              Model.M.G.add_vertex g dst;

            Model.M.G.add_edge g src dst
          ) edges;

          Ok g
