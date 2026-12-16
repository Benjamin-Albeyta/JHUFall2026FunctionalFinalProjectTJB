open OUnit2
open Processing

  
let table = Table.load "data.csv" |> Table.extract_table
let map = Table.table_to_pos_map table
let test1 _ = 
  let csv_string = Table.table_to_csv table in
  let actual_csv = 
  "name,age,score\nAlice,20,85\nBob,,92\nCharlie,21,78" in
  assert_equal actual_csv csv_string 

let test2 _ = 
  let headers = Iarray.to_list table.headers in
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
  let expected_cell = Some (Cell.StringCell "Bob") in
  assert_equal expected_cell (cell 1 0);
  let expected_cell2 = Some (Cell.IntCell 92) in
  assert_equal expected_cell2 (cell 1 2)    

let test5 _ =
  let cell = Table.PosMap.find (1, 0) map in
  let expected_cell = Some (Cell.StringCell "Bob") in
  assert_equal expected_cell cell;
  let cell2 = Table.PosMap.find (1, 2) map in
  let expected_cell2 = Some (Cell.IntCell 92) in
  assert_equal expected_cell2 cell2

let test6 _ = 
  let missing_cell = [(1, 1)] in
  assert_equal (Table.missing_cells map) missing_cell

let map2 = Table.PosMap.add (1, 1) (Some (Cell.IntCell 95)) map
let test7 _ = 
  let missing_cell = [] in
  assert_equal (Table.missing_cells map2) missing_cell

let int_opt_of_cell = function Some (Cell.IntCell v) -> Some v | _ -> None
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
  let col = Iarray.to_list (Iarray.map Cell.to_string (Iarray.get table.columns 0)) in
  let expected_col = ["Alice"; "Bob"; "Charlie"] in
  assert_equal expected_col col

let test12 _ = 
  let t = Table.load "data_types.csv" |> Table.extract_table in
  let m = Table.table_to_pos_map t in
  let complete_t = Table.complete_rows_table t in
  let (_, _, rows) = Table.table_to_string complete_t in
  assert_equal (Table.map_to_csv t.headers m) (Table.table_to_csv t);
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
                         "all missing test" >:: test13;
                         "save test" >:: test12;]
(* 
                        



let () = run_test_tt_main series *)

