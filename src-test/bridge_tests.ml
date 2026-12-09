(* Import the graph from the CSV files. *)
open OUnit2
let load_graph () =
  match Model.M.csvs_to_graph
    (fun s -> s)
    "verticies_test.csv"
    "edges_test.csv"
  with
  | Ok g -> g
  | Error msg -> failwith msg
let g = load_graph ()

let sdict = Model.M.get_state_dict g
let dgp = Model.M.get_random_dgp sdict g
let dm = Model.M.sample 10 g dgp

let vertices = ["X1"; "X2"; "X3"]

let lines = Bridge.datamap_to_csv (Iarray.of_list vertices) dm

let () =
  match Processing.Table.save_csv_string "test.csv" lines with
  | Ok () -> ()
  | Error msg -> failwith msg

let table = Processing.Table.load "test.csv" |> Processing.Table.extract_table

let string_table = Processing.Table.table_to_csv table

let test1 _ = 
  assert_equal lines string_table


let () =
  test1 ();
  print_endline "Output to CSV tests passed!"
