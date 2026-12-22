open OUnit2
open Processing

open Data
module D = Make_Data(Datum)
module Bridge = Processing.Bridge

  
let table = Table.load "data.csv" |> Table.extract_table
let map = Table.table_to_pos_map table
let test1 _ = 
  let csv_string = Table.table_to_csv table in
  let actual_csv = 
  "name,age,score\nAlice,20,85\nBob,,92\nCharlie,21,78" in
  assert_equal actual_csv csv_string 

let test2 _ = 
  let headers = Iarray.to_list table.col_ids in
  let kinds = Iarray.to_list (Table.column_types table) in
  let expected_headers = ["name"; "age"; "score"] in
  let expected_kinds = ["string"; "int"; "int"] in
  assert_equal expected_headers headers;
  assert_equal expected_kinds kinds

let test3 _ =
  let row = Iarray.to_list (Iarray.map Cell.to_string (Iarray.get (Table.rows table) 0)) in
  let expected_row = ["Alice"; "20"; "85"] in
  assert_equal expected_row row

let cell r c = Iarray.get (Iarray.get (Table.rows table) r) c
let test4 _ =
  let expected_cell = Some (Data.StringCell "Bob") in
  assert_equal expected_cell (cell 1 0);
  let expected_cell2 = Some (Data.IntCell 92) in
  assert_equal expected_cell2 (cell 1 2)    

let test5 _ =
  let cell = Table.PosMap.find (1, 0) map in
  let expected_cell = Some (Data.StringCell "Bob") in
  assert_equal expected_cell cell;
  let cell2 = Table.PosMap.find (1, 2) map in
  let expected_cell2 = Some (Data.IntCell 92) in
  assert_equal expected_cell2 cell2

let test6 _ = 
  let missing_cell = [(1, 1)] in
  assert_equal (Table.missing_cells map) missing_cell

let map2 = Table.PosMap.add (1, 1) (Some (Data.IntCell 95)) map
let test7 _ = 
  let missing_cell = [] in
  assert_equal (Table.missing_cells map2) missing_cell

let int_opt_of_cell = function Some (Data.IntCell v) -> Some v | _ -> None
let test8 _ = 
  assert_equal (Some 20) (int_opt_of_cell (cell 0 1));
  assert_equal (Some 92) (int_opt_of_cell (cell 1 2));
  assert_equal None (int_opt_of_cell (cell 1 1))

let test9 _ =
  let key_grouping = Iarray.get (Grouping.present_mask (Table.rows table)) 0 in
  let expected_grouping = [true; true; true] in
  assert_equal expected_grouping (Iarray.to_list key_grouping)

let test10 _ =
  let bindings = List.hd (Grouping.BoolArrayMap.bindings (Grouping.mapping_of_table table)) in
  let expected_bindings =
    (Iarray.of_list [true; false; true], [1]) in
  assert_equal expected_bindings bindings;
  assert_equal (ResultM.return (Grouping.mapping_of_table table)) (Grouping.mapping_of_path "data.csv")

let test11 _ =
  let col = Iarray.to_list (Iarray.map Cell.to_string (Iarray.get table.values 0)) in
  let expected_col = ["Alice"; "Bob"; "Charlie"] in
  assert_equal expected_col col

let test12 _ = 
  let t = Table.load "data_types.csv" |> Table.extract_table in
  let m = Table.table_to_pos_map t in
  let complete_t = Table.complete_rows_table t in
  let (_, _, rows) = Table.table_to_string complete_t in
  assert_equal (Table.map_to_csv t.col_ids m) (Table.table_to_csv t);
  assert_equal (Ok ()) (Table.save "data_types_saved.csv" t);
  assert_equal (Ok ()) (Table.save_csv_string "data_types_saved.csv" (Table.table_to_csv t));
  assert_equal ("21") (Iarray.get (Iarray.get rows 0) 1);
  assert_equal false (Cell.is_present (Iarray.get (Iarray.get (Table.rows t) 1) 1));
  assert_equal false (Cell.is_present (Iarray.get (Iarray.get (Table.rows t) 1) 3));
  assert_equal (Table.column_types complete_t) (Iarray.of_list ["string"; "int"; "int"; "bool"; "float"])

let test13 _ =
  assert_equal (Table.load "all_missing.csv") (Error "column \"age\": all values are missing"); 
  assert_equal (Table.load "data_types_bad.csv") (Error "column \"score\": value \"7.8\" cannot be parsed as int");
  assert_equal (Table.load "empty.csv") (Error "Empty CSV, No Header");
  assert_equal (Table.load "data_bad_shapes.csv") (Error "line 5: expected 5 fields")

let test14 _ =
  assert_equal [1; 2; 3] (iarray_unique Int.compare (Iarray.of_list [3; 2; 1; 3; 1; 2; 3]) |> Iarray.to_list)

let test15 _ = 
  assert_equal [1; 3] (D.booslice (Iarray.of_list [1; 2; 3; 4]) [true; false; true; false]  |> Iarray.to_list)

let test16 _ =
  let t = Table.load "data_types.csv" |> Table.extract_table in
  assert_equal true (Table.is_normal t);
  let extra_header =
    {
      t with col_ids = Iarray.append t.col_ids (Iarray.of_list ["extra"]);
    }
  in
  assert_equal false (Table.is_normal extra_header);
  let no_columns =
    {
      t with values = Iarray.of_list [];
    }
  in
  assert_equal false (Table.is_normal no_columns);
  assert_equal 5 (Table.ncols t);
  let s = Table.slice_col t ["age"; "score"] in
  assert_equal 2 (Table.ncols s);
  assert_equal ["age"; "score"] (Iarray.to_list s.col_ids);
  assert_equal true (Table.equal_col "age" "age");
  assert_equal 0 (Table.compare_col "age" "age");
  assert_equal t.values (Table.values t);
  assert_equal (Some (Data.StringCell "Charlie")) (Table.find t 2 "name");
  let s1 = Table.slice_row t ["3"; "1"] in
  assert_equal 2 (Table.nrows s1);
  assert_equal ["3"; "1"] (Iarray.to_list s1.row_ids);
  assert_equal t.col_ids s1.col_ids;
  let s2 = Table.booslice_row t [true; false; true] in
  assert_equal ["1"; "3"] (Iarray.to_list s2.row_ids);
  assert_equal 2 (Table.nrows s2);
  let s3 = Table.booslice_col t [true; false; true; false; true] in
  assert_equal ["name"; "score"; "gpa"] (Iarray.to_list s3.col_ids);
  assert_equal 3 (Table.ncols s3);
  assert_equal [Some (Data.IntCell 20); None; Some (Data.IntCell 21)] (Table.get_col t "age" |> Iarray.to_list);
  assert_equal [Some (Data.StringCell "Bob")] (Table.get_row (Table.slice_col t ["name"]) "2" |> Iarray.to_list);
  let s4 = Table.sort_col t in
  assert_equal ["age"; "gpa"; "name"; "score"; "student"] (Iarray.to_list s4.col_ids);
  assert_equal t (Table.sort_row (Table.slice_row t ["2"; "1"; "3"]));
  let s5 = Table.map Cell.to_string t in
  assert_equal ["Charlie"; "21"; "78"; "false"; "3.2"] (Table.get_row s5 "3" |> Iarray.to_list);
  let s6 = Table.map_col (fun col -> Iarray.map (fun cell -> match cell with Some (Data.IntCell v) -> Some (Data.IntCell (v + 1)) | _ -> cell) col) t in
  assert_equal [Some (Data.IntCell 21); None; Some (Data.IntCell 22)] (Table.get_col s6 "age" |> Iarray.to_list);
  let s7 = Table.map_row (fun row -> Iarray.map (fun cell -> match cell with Some (Data.IntCell v) -> Some (Data.IntCell (v + 1)) | _ -> cell) row) t in
  assert_equal [None; Some (Data.IntCell 21); Some (Data.IntCell 86); Some (Data.BoolCell true); Some (Data.FloatCell 3.1)] (Table.get_row s7 "1" |> Iarray.to_list);
  let s8 = Table.fold_down_row (fun acc cell -> match cell with Some (Data.IntCell v) -> acc + v | _ -> acc) (Iarray.of_list [0; 0; 0; 0; 0]) t in
  assert_equal [0; 41; 163; 0; 0] (Iarray.to_list s8);
  let s9 = Table.fold_left_col (fun acc cell -> match cell with Some (Data.IntCell v) -> acc + v | _ -> acc) (Iarray.of_list [0; 0; 0]) t in
  assert_equal [105; 0; 99] (Iarray.to_list s9)

  let test17 _ =
    let df = 
      Vmap.empty
      |> Vmap.add "X1" (Iarray.of_list [Some (Data.IntCell 3); None])
      |> Vmap.add "X2" (Iarray.of_list [Some (Data.StringCell "a"); Some (Data.StringCell "b")])
    in
    let m = dataoptmap_to_datamap df in
    assert_equal [Data.IntCell 3; Data.StringCell "NA"] (Vmap.find "X1" m |> Iarray.to_list);
    assert_equal [Data.StringCell "a"; Data.StringCell "b"] (Vmap.find "X2" m |> Iarray.to_list)
  
  let test18 _ =
    let t = Table.load "data_types.csv" |> Table.extract_table in
    (* a file that does not exist *)
    assert_bool "load missing file" (Result.is_error (Table.load "missing_file.csv"));
    (* saving into a folder that does not exist *)
    assert_bool "save into missing folder" (Result.is_error (Table.save "missing_folder/data_types_saved.csv" t));
    (* extract_table on an Error *)
    assert_raises (Invalid_argument "Table.extract_table: not a table") 
      (fun () -> Table.extract_table (Result.error "not a table"));
    (* map_to_csv: one cell cannot fill a row of two columns *)
    assert_raises (Invalid_argument "Position map does not have a complete set of rows")
      (fun () -> Table.map_to_csv (Iarray.of_list ["a"; "b"]) (Table.PosMap.singleton (0, 0) None));
    (* map_to_csv: a map with no columns *)
    assert_equal "" (Table.map_to_csv (Iarray.of_list [])Table.PosMap.empty);
    (* No complete rows in the table *)
    assert_raises (Invalid_argument "Table.complete_rows_table: no complete rows in the table")
      (fun () -> Table.complete_rows_table (Table.slice_row t ["1"; "2"]));
    (* a table with no columns has no rows *)
    assert_equal 0 (Table.nrows (Table.slice_col t []));
    (* a column name that is not in the table *)
    assert_raises (Invalid_argument "Table.slice_col: a slicing column is not in data table")
      (fun () -> Table.slice_col t ["nonexistent"])
    (* match Table.slice_col t ["nonexistent"] with
    | exception e -> assert_equal "Processing.Invalid_input" (Printexc.to_string e)
    | _ -> assert_failure "expected an exception for an unknow column" *)

  (** Bridge tests table -> map -> csv *)
  let test19 _ = 
    let dm = Bridge.table_to_dataopt_map table |> dataoptmap_to_datamap in
    (* check csv output *)
    assert_equal "name,age,score\nAlice,20,85\nBob,NA,92\nCharlie,21,78" 
      (Bridge.datamap_to_csv table.col_ids dm);
    (* header: weight is not in the map *)
    assert_raises (Invalid_argument "Bridge.datamap_to_csv: no column for weight")
      (fun () -> Bridge.datamap_to_csv (Iarray.of_list ["name"; "weight"; "score"]) dm)
  
  (** Bridge test vertex file + edge file -> graph *)
  let test20 _ =
    begin
      match Bridge.csvs_to_graph (fun s -> s) "verticies_test.csv" "edges_test.csv" with
      | Ok g -> 
        assert_equal 7 (Bridge.DAG.G.nb_vertex g);
        assert_equal 9 (Bridge.DAG.G.nb_edges g);
        assert_equal true (Bridge.DAG.G.mem_vertex g "X1");
        assert_equal true (Bridge.DAG.G.mem_edge g "X2" "X1");
      | Error msg -> assert_failure ("Bridge.csvs_to_graph failed: " ^ msg)
    end;
    assert_equal (Ok 6) (Result.map Bridge.DAG.G.nb_vertex (Bridge.csvs_to_graph (fun s -> s) "bad_edges_test.csv" "edges_test.csv"));
    assert_equal (Ok 2) (Result.map Bridge.DAG.G.nb_edges (Bridge.csvs_to_graph (fun s -> s) "data_types.csv" "data.csv"));
    assert_equal true (Result.is_error (Bridge.csvs_to_graph (fun s -> s) "verticies_test.csv" "bad_edges_test.csv"));
    assert_equal true (Result.is_error (Bridge.csvs_to_graph (fun s -> s) "bad_verticies_test.csv" "edges_test.csv"));
    assert_equal true (Result.is_error (Bridge.csvs_to_graph (fun s -> s) "verticies_test.csv" "none.csv"))


  let series =
    "Student tests" >::: [ "csv test" >:: test1;
                          "column type test" >:: test2;
                          "row test" >:: test3; 
                          "read cell test from table" >:: test4;
                          "read cell test from map" >:: test5;
                          "missing cell test" >:: test6;
                          "no missing cell test" >:: test7;
                          "int cell test" >:: test8;
                          "grouping test" >:: test9;
                          "bindings test" >:: test10;
                          "column test" >:: test11;
                          "save test" >:: test12;
                          "all missing test" >:: test13;
                          "unique test" >:: test14;
                          "bool slice test" >:: test15;
                          "normal table test" >:: test16;
                          "datumopt test" >:: test17;
                          "error handling test" >:: test18;
                          "bridge conversion test" >:: test19;
                          "bridge graph test" >:: test20;
                          ]
(* 
                        



let () = run_test_tt_main series *)

