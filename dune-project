(lang dune 3.24)
(generate_opam_files true)
(authors "Trung Phung" "Benjamin Albeyta" "Jung Yoon")
(maintainers "balbeyt1@jh.edu" "tphung1@jh.edu" "jyoon72@jh.edu")
(package
 (name MissingDataImputations) ; put in your own project name here
 (allow_empty)
 (synopsis "Takes a data set, as well as graph information in the form of vertex and edges and generates missing information within that dataset based on both the given data as well as graph data.")
 (description "Missing data is a pervasive problem in data science. It happens when there are ? or NA symbol in the data table, instead of the usual values. This project is the state-of-the-art imputation algorithm for data missing-not-at-random. This will be accomplished through the use of a variety of sampling techniques, such as a sample from an assumed uniform distribution, or gibbs sampling; in relation to user provided CSV data sets; and a graph giving the relations between the provided data.")
 (depends ; one for each opam dependency
  ocamlgraph ; example dependency
  (ounit2 (>= 2.2.7)) ;  e.g. when you require a specific version
  (ocaml (>= 5.5.0))
))