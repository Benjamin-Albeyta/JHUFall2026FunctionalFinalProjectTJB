open Cmdliner
open Cmdliner.Term.Syntax

type method_kind = Em | Mice | Pm
let method_conv : method_kind Arg.conv  = 
	Arg.enum [
		("em", Em);
		("mice", Mice);
		("pm", Pm);
	]

let method_to_string (m : method_kind) : string =
  match m with
  | Em -> "em"
  | Mice -> "mice"
  | Pm -> "pm"

let load_graph (vertex_filename : string) (edge_filename : string) : (Mgraph.MDag.t, string) result =
  match Bridge.csvs_to_graph
    (fun s -> s)
    vertex_filename
    edge_filename
  with
  | Ok g -> Ok g
  | Error msg -> Error msg


let missing_mask (col : 'a option iarray) : Data.datum option iarray=
  Iarray.map 
    (fun x -> if Option.is_none x then Some (Data.BoolCell false) else Some (Data.BoolCell true)) col

let add_indicators (pair : (string * string) iarray) (df : Data.dataopt Processing.Vmap.t) : Data.dataopt Processing.Vmap.t =
  Iarray.fold_left 
    (fun acc (x, r) -> Processing.Vmap.add r (Processing.Vmap.find x acc |> missing_mask) acc) df pair

let add_indicator_vertices (g : Mgraph.MDag.t) (pair: (string * string) iarray): Mgraph.MDag.t =
  Iarray.iter (fun (_, r) -> Mgraph.MDag.add_vertex g r) pair;
  g

let pair_synthetic_XR (g : Mgraph.MDag.t) : (string * string) iarray =
  Mgraph.MDag.fold_vertex (fun v acc -> v :: acc) g []
  |> List.sort compare
  |> List.map (fun x -> (x, "R_" ^ x))
  |> Iarray.of_list

let impute (data_filename : string) (vertex_filename : string) (edge_filename : string) (m : method_kind) : (unit, string) result =
  ignore m; (* Currently, not used *)
  match load_graph vertex_filename edge_filename with
  | Error msg -> Error msg
  | Ok g ->
    match Processing.Table.load data_filename with
    | Error msg -> Error msg
    | Ok missing_data ->
      match Processing.Table.complete_rows_table missing_data with
      | exception Invalid_argument msg -> Error msg
      | complete_data ->
        let headers = complete_data.Processing.Table.headers in
        (* It will create a list of pairs of the form (X, R_X) in Iarrayfor each column in the table *)
        let pair = Iarray.map (fun x -> (x, "R_" ^ x)) headers in
        let g = add_indicator_vertices g pair in
        let missing_data = 
          let df = Bridge.table_to_dataopt_map missing_data in
          add_indicators pair df
        and complete_data = 
          let df = Bridge.table_to_dataopt_map complete_data in
          add_indicators pair df
          |> Model.M.dataoptmap_to_datamap in

        (* 9. Fit data using only complete data *)
        let fitted_dgp = Model.M.fit_complete_case complete_data g in
        (* 10. Impute the missing data *)
        let imputed_data = Model.M.impute missing_data g fitted_dgp in
        (* 11. Save imputed data to file *)
        let impute_data_csv = Bridge.datamap_to_csv headers imputed_data in
        let _ = Processing.Table.save_csv_string "example1-impute_data.csv" impute_data_csv in
        Ok ()

let states_for_column (i : int) : Data.data = 
  match i mod 3 with 
  | 0 -> Iarray.of_list [Data.IntCell 0; Data.IntCell 1; Data.IntCell 2]
  | 1 -> Iarray.of_list [Data.StringCell "hi"; Data.StringCell "hello"; Data.StringCell "hola"]
  | _ -> Iarray.of_list [Data.FloatCell 0.3; Data.FloatCell 0.4; Data.FloatCell 1.9] 

let synthetic_statemap (pair : (string * string) iarray) : Model.M.datamap =
  let rcal = Iarray.of_list [Data.BoolCell true; Data.BoolCell false] in
  Seq.fold_left 
    (fun acc (i, (x, r)) -> 
      acc |> Model.M.assign_statemap x (states_for_column i)
          |> Model.M.assign_statemap r rcal
    )      
    Model.M.empty_datamap (Iarray.to_seqi pair)
 
let impute_from_synthetic (vertex_filename : string) (edge_filename : string) (m : method_kind) (n : int) : (unit, string) result =
  ignore m; (* Currently, not used *)
  match load_graph vertex_filename edge_filename with
  | Error msg -> Error msg
  | Ok g -> 
    let pair = pair_synthetic_XR g in
    let headers = Iarray.map fst pair in
    let g_with_indicator = add_indicator_vertices g pair in
    let statemap = synthetic_statemap pair in
    let true_dgp = Model.M.get_random_params statemap g_with_indicator in
    let true_data = Model.M.sample n g_with_indicator true_dgp in
    let missing_data = Model.M.make_missing (Iarray.to_list pair) true_data in
    let missing_data_csv = 
      missing_data |> Model.M.dataoptmap_to_datamap |> Bridge.datamap_to_csv headers in
    let _ = Processing.Table.save_csv_string "example1-synthetic-missing_data.csv" missing_data_csv in
    match Processing.Table.load "example1-synthetic-missing_data.csv" with
    | Error msg -> Error msg
    | Ok missing_data ->
      match Processing.Table.complete_rows_table missing_data with
      | exception Invalid_argument msg -> Error msg
      | complete_data ->
        let missing_data = Bridge.table_to_dataopt_map missing_data |> add_indicators pair
        and complete_data = Bridge.table_to_dataopt_map complete_data |> add_indicators pair
                            |> Model.M.dataoptmap_to_datamap in
        let fitted_dgp = Model.M.fit_complete_case complete_data g in
        let imputed_data = Model.M.impute missing_data g fitted_dgp in
        let impute_data_csv = Bridge.datamap_to_csv headers imputed_data in
        let _ = Processing.Table.save_csv_string "example1-synthetic-impute_data.csv" impute_data_csv in
        Ok ()

type command = 
  | Impute of string * string * string * method_kind
  | Impute_from_synthetic of string * string * method_kind * int

let run (command : command) : (unit, string) result =
  match command with
  | Impute (data_filename, vertex_filename, edge_filename, m) ->
    impute data_filename vertex_filename edge_filename m
  | Impute_from_synthetic (vertex_filename, edge_filename, m, n) ->
    impute_from_synthetic vertex_filename edge_filename m n

let vertex_arg pos_n =
  let doc = "A .csv file containing all vertices/variables in your graph" in
  Arg.(required & pos pos_n (some' non_dir_file) None & info [] ~docv:"VERTEXFILE" ~doc)

let edge_arg pos_n =
  let doc = "A .csv file containing the adjacency matrix for your graph" in
    Arg.(required & pos pos_n (some' non_dir_file) None & info [] ~docv:"EDGEFILE" ~doc)

let method_arg =
  let doc = "The imputation method to use (em, mice, or pm)" in
  Arg.(value & opt method_conv Em & info ["m"; "method"] ~docv:"METHOD" ~doc)

let impute_cmd =
  let doc = "Impute missing data given the data file and the graph files" in
  (* Cmd.info "impute" ~doc is the description of the command *)
  (* Cmd.make creates a command from the info and the arguments *)
  Cmd.make (Cmd.info "impute" ~doc ~exits:[]) @@
  Term.term_result' @@
  let+ data_filename =
    let doc = "Data file should be a .csv file" in
    Arg.(required & pos 0 (some' non_dir_file) None & info [] ~docv:"DATAFILE" ~doc)
  and+ vertex_filename = vertex_arg 1
  and+ edge_filename = edge_arg 2
  and+ method_name = method_arg
  in
  run (Impute (data_filename, vertex_filename, edge_filename, method_name))

let impute_from_synthetic_cmd =
  let doc = "Impute missing data from synthetic data given the graph files" in
  Cmd.make (Cmd.info "impute_from_synthetic" ~doc ~exits:[]) @@
  Term.term_result' @@
  let+ vertex_filename = vertex_arg 0
  and+ edge_filename = edge_arg 1
  and+ method_name = method_arg
  and+ n = 
    let doc = "Number of rows to generate" in
    Arg.(required & pos 2 (some' int) None & info [] ~docv:"NUM_ROWS" ~doc)
  in
  run (Impute_from_synthetic (vertex_filename, edge_filename, method_name, n))

let cmd : unit Cmd.t =
  Cmd.group (Cmd.info "impute.exe" ~exits:[]) [impute_cmd; impute_from_synthetic_cmd]

let () = exit (Cmd.eval cmd) 

  (* From the project folder and in the command line, 
  run this command: 
    ./impute.exe impute example1_data.csv vertices_test.csv edges_test.csv -m em
    ./impute.exe impute_from_synthetic vertices_test.csv edges_test.csv 1000 
  currently arguments do nothing as impute functions is hard coded 
  like in test_model.ml but I consider this hooked in for now.  *)

(* 
Flow:
load_graph vertex_filename edge_filename
Processing.Table.load data_filename, then extract_table
complete_rows_table
Bridge.table_to_dataopt_map
fit_complete_case
impute
datamap_to_csv, then save_csv_string 
*)
