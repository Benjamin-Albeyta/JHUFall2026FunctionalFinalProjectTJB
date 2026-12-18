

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

let load_graph (vertex_filename : string) (edge_filename : string) : (Model.M.G.t, string) result =
  match Bridge.csvs_to_graph
    (fun s -> s)
    vertex_filename
    edge_filename
  with
  | Ok g -> Ok g
  | Error msg -> Error msg


let impute (data_filename : string) (vertex_filename : string) (edge_filename : string) (m : method_kind) : (unit, string) result =
  (* match load_graph vertex_filename edge_filename with
  | Error msg -> Error msg
  | Ok g -> *)
  (* 1. Define the possible values each variable can take *)
  let x1cal = Iarray.of_list [Cell_type.IntCell 0; Cell_type.IntCell 1; Cell_type.IntCell 2]
  and x2cal = Iarray.of_list [Cell_type.StringCell "hi"; Cell_type.StringCell "hello"; Cell_type.StringCell "hola"]
  and x3cal = Iarray.of_list [Cell_type.FloatCell 0.3; Cell_type.FloatCell 0.4; Cell_type.FloatCell 1.9]
  and rcal = Iarray.of_list [Cell_type.BoolCell true; Cell_type.BoolCell false] in
  let state_dict =
    Model.M.empty_datamap
    |> Model.M.assign_state_dict "X1" x1cal |> Model.M.assign_state_dict "X2" x2cal
    |> Model.M.assign_state_dict "X3" x3cal |> Model.M.assign_state_dict "R1" rcal
    |> Model.M.assign_state_dict "R2" rcal  |> Model.M.assign_state_dict "R3" rcal
  in
  let pair_XR = [("X1", "R1") ; ("X2", "R2") ; ("X3", "R3")] in
  let g = Model.M.G.create () in
  let () =
    Model.M.G.add_vertex g "X1"; Model.M.G.add_vertex g "X2"; Model.M.G.add_vertex g "X3";
    Model.M.G.add_vertex g "R1"; Model.M.G.add_vertex g "R2"; Model.M.G.add_vertex g "R3";
    Model.M.G.add_edge g "X2" "X1";
    Model.M.G.add_edge g "X3" "X2";
    Model.M.G.add_edge g "X3" "X1";
    Model.M.G.add_edge g "R1" "X2";
    Model.M.G.add_edge g "R1" "X3";
    Model.M.G.add_edge g "R2" "R1";
    Model.M.G.add_edge g "R2" "X3";
    Model.M.G.add_edge g "R3" "X1";
    Model.M.G.add_edge g "R3" "R2"
  in
    let true_dgp = Model.M.get_random_dgp state_dict g in
  (* 3. Random distribution map / Data Generating Process (DGP) *)
  let sample_true_data (n : int) = Model.M.sample n g true_dgp in
  let true_data = sample_true_data 10000 in
  (* 4. Save true data to file *)
  let true_data_csv = Bridge.datamap_to_csv (Iarray.of_list ["X1";"X2";"X3"]) true_data in
  let _ = Processing.Table.save_csv_string "example1-true_data.csv" true_data_csv in
  (* 5. Make missing data from the true data *)
  let missing_data = Model.M.make_missing pair_XR true_data in
  (* 6. Save missing data to file *)
  let missing_data_csv = missing_data |> Model.M.dataoptmap_to_datamap
    |> Bridge.datamap_to_csv (Iarray.of_list ["X1";"X2";"X3"]) in
  let _ = Processing.Table.save_csv_string "example1-missing_data.csv" missing_data_csv in
  (* 8. Read the missing data file *)
  let missing_data = Processing.Table.extract_table @@ Processing.Table.load "example1-missing_data.csv" in
  let complete_data = Processing.Table.complete_rows_table missing_data in
  let convert (t : Processing.Table.t) =
    let df = Bridge.table_to_dataopt_map t in
    let missing_mask col =
      Iarray.map 
        (fun x -> if x == None then Some (Cell_type.IntCell 0) else Some (Cell_type.IntCell 1)) col
    in
    List.fold_left 
      (fun acc (x, r) -> Model.M.Vmap.add r (Model.M.Vmap.find x acc |> missing_mask) acc) df pair_XR
  in
  let missing_data = convert missing_data
  and complete_data = convert complete_data |> Model.M.dataoptmap_to_datamap in
  (* 9. Fit data using only complete data *)
  let fitted_dgp = Model.M.fit_complete_case complete_data g in
  (* 10. Impute the missing data *)
  let imputed_data = Model.M.impute missing_data g fitted_dgp in
  (* 11. Save imputed data to file *)
  let impute_data_csv = Bridge.datamap_to_csv (Iarray.of_list ["X1";"X2";"X3"]) imputed_data in
  let _ = Processing.Table.save_csv_string "example1-impute_data.csv" impute_data_csv in
  Ok ()

let impute_cmd =
  let doc = "Impute missing data given the data file and the graph files" in
  (* Cmd.info "impute" ~doc is the description of the command *)
  (* Cmd.make creates a command from the info and the arguments *)
  Cmd.make (Cmd.info "impute" ~doc ~exits:[]) @@
  Term.term_result' @@
  let open Arg in
  let+ data_filename =
    let doc = "Data file should be a .csv file" in
    required & pos 0 (some' non_dir_file) None & info [] ~docv:"DATAFILE" ~doc
  and+ vertex_filename =
    let doc = "A .csv file containing all vertices/variables in your graph" in
    required & pos 1 (some' non_dir_file) None & info [] ~docv:"VERTEXFILE" ~doc
  and+ edge_filename =
    let doc = "A .csv file containing the adjacency matrix for your graph" in
    required & pos 2 (some' non_dir_file) None & info [] ~docv:"EDGEFILE" ~doc
  and+ method_name =
    let doc = "Imputation method ($(docv) must be em, mice or pm)." in
    Arg.(value & opt method_conv Em & info ["m"; "method"] ~docv:"METHOD" ~doc)
  in
  impute data_filename vertex_filename edge_filename method_name

let cmd : unit Cmd.t =
  Cmd.group (Cmd.info "impute.exe" ~exits:[]) [impute_cmd]

let () = exit (Cmd.eval cmd) 

  (* From the project folder and in the command line, 
  run this command:./impute.exe impute data.csv data.csv data.csv -m em, 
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
