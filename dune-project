(lang dune 3.24)
(generate_opam_files true)
(authors "Trung Phung" "Benjamin Albeyta" "Jung Yoon")
(maintainers "balbeyt1@jh.edu" "" "")
(package
 (name ImputationPlaceholder) ; put in your own project name here
 (allow_empty)
 (synopsis "An OCaml library for Helpful Helloing")
 (description "A longer description")
 (depends ; one for each opam dependency
  ocamlgraph ; example dependency
  (ounit2 (>= 2.2.7)) ;  e.g. when you require a specific version
  (ocaml (>= 5.5.0))
))