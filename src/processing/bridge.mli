open Processing
open Mgraph

module DAG : module type of Make_DAG(Vertex)
module UG : module type of Make_UG(Vertex)

(** [table_to_dataopt_map t] Convert a table to a dataopt_map. *)
val table_to_dataopt_map : Cell.t Processing.Table.t -> Processing.dataopt_map

(** [datamap_to_csv headers datamap] Convert a datamap to a CSV string. The columns are written in the order of [headers].
    Raises [Invalid_argument] if a name in [headers] is not in [datamap], or if the columns have different lengths. *)
val datamap_to_csv : string iarray -> Processing.datamap -> string

(** [csvs_to_graph vertex_of_string vertex_path edge_path] Convert CSV files to a graph *)
val csvs_to_graph :
  (string -> Mgraph.Vertex.t) ->
  string ->
  string ->
  (DAG.graph, string) result
