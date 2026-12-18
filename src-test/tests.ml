open OUnit2

let series =
  "Tests" >::: [
    "processing tests" >:: Processing_tests.series
    ; "pmf and cpmf tests" >:: Test_cpmf.series
    ; "model tests" >:: Test_model.series
  ]

let () = run_test_tt_main series