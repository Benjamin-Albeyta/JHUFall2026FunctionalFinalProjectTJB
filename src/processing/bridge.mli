val datamap_to_csv : string iarray -> Model.M.datamap -> string
(** [datamap_to_csv headers datamap] Convert a datamap to a CSV string *)

val csvs_to_graph :
  (string -> Model.M.vertex) ->
  string ->
  string ->
  (Model.M.G.t, string) result
(** [csvs_to_graph vertex_of_string vertex_path edge_path] Convert CSV files to a graph *)
