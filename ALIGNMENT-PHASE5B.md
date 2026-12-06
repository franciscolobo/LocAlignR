# Phase 5B: data exports and workspace controls

- The Hide/Restore sidebar control is global. Its session state is retained across tabs.
- Taxonomy has a Maximize/Restore visualization button: controls are hidden without unmounting, and plot heights grow. All plots and tables remain available; sidebar visibility is independent.
- Search results > Export results provides CSV, TSV, existing Excel, XML and HTML report downloads. These cover all returned HSPs, not the filtered table. XML is the current normalized document, not necessarily byte-identical to the aligner output. Existing Excel and HTML report implementations are unchanged. Search strategy and job report downloads stay in the search sidebar.
- CSV/TSV include stable XML row/query/hit/HSP ordinals, native query span and percentage, exact XML scores and E-values, alignment statistics and joined metadata. No-hit queries are represented in XML, not HSP tables.
- Pairwise > Export provides HTML, text, aligned FASTA, and ungapped HSP FASTA. Both FASTA variants contain the selected HSP only; translated searches contain amino-acid strings with native coordinate labels and frames. Reverse coordinates are retained as reported. No external sequence retrieval is performed.
- No additional dependencies. Existing graphics and preferences unchanged. Phase 5C will update the complete HTML report.
