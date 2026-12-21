open Data
open Processing
open Mgraph

module DAG = Make_DAG(Vertex)
module UG = Make_UG(Vertex)

let table_to_dataopt_map (t : Cell.t Processing.Table.t) : Processing.dataopt_map =
  Seq.fold_left 
    (fun acc (i, header) -> Processing.Vmap.add header (Iarray.get t.values i) acc) 
    Processing.Vmap.empty (Iarray.to_seqi t.col_ids)

let datamap_to_csv (headers : string iarray) (dm : Processing.datamap) : string =
  let cols = Iarray.map 
              (fun header -> 
                match Vmap.find_opt header dm with
                | Some col -> col
                | None -> invalid_arg ("Bridge.datamap_to_csv: no column for " ^ header)) 
              headers 
  in
  let nrows = if Iarray.length cols = 0 then 0 else Iarray.length (Iarray.get cols 0) in
  if Iarray.exists (fun col -> Iarray.length col <> nrows) cols then
    invalid_arg "Bridge.datamap_to_csv: columns have different lengths";
  let header_line = String.concat "," (Iarray.to_list headers) in
  let row_line r : string = 
    String.concat ","
      (Iarray.to_list (Iarray.map (fun col -> Datum.to_string (Iarray.get col r)) cols))
  in
  String.concat "\n" (header_line :: List.init nrows row_line)

let csvs_to_graph
  (vertex_of_string : string -> vertex) (vertex_path : string) (edge_path : string)
  : (DAG.graph, string) result =
  
  (* Read the first column of the vertex CSV. *)
  let read_vertices (path : string) : (vertex list, string) result =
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
  let read_edges (path : string) : ((vertex * vertex) list, string) result =
    match Processing.Csv.read_columns path with
    | Error msg -> Error msg
    | Ok (_, src :: dst :: _) ->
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
          let g = DAG.G.create () in

          (* Add all explicitly listed vertices. *)
          List.iter (DAG.G.add_vertex g) vertices;

          (* Add the directed edges. *)
          List.iter (fun (src, dst) ->

            (* Ensure both endpoints exist. *)
            if not (DAG.G.mem_vertex g src) then
              DAG.G.add_vertex g src;

            if not (DAG.G.mem_vertex g dst) then
              DAG.G.add_vertex g dst;

            DAG.G.add_edge g src dst
          ) edges;

          Ok g
