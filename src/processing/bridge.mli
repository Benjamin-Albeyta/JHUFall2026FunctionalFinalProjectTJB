(** [table_to_dataopt_map t] Convert a table to a dataopt_map. *)
val table_to_dataopt_map : Processing.Table.t -> Model.M.dataopt_map

(** [datamap_to_csv headers datamap] Convert a datamap to a CSV string. The columns are written in the order of [headers].
    Raises [Invalid_argument] if a name in [headers] is not in [datamap], or if the columns have different lengths. *)
val datamap_to_csv : string iarray -> Model.M.datamap -> string

(** [csvs_to_graph vertex_of_string vertex_path edge_path] Convert CSV files to a graph *)
val csvs_to_graph :
  (string -> Model.M.vertex) ->
  string ->
  string ->
  (Model.M.G.t, string) result
