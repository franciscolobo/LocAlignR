# Run from repository root: Rscript scripts/validation/test_masking.R
source('scripts/validation/validate_alignments.R')
for (case in list(c('NTTTNLITKNL',11),c('NTTTNLITKNL',11),
                  c('SWYG*SYYYAYS',12),c('SWYG*SYYYAY',11))) {
  residues <- case[1]; n <- as.integer(case[2])
  x <- validation_identity_counts(strrep('X',n),residues,residues,'tblastx')
  stopifnot(x$direct==0L,x$masked==n,x$total==n)
}
stopifnot(validation_identity_counts('X','K','+','tblastx')$total==0L,
          validation_identity_counts('X','K','K','blastn')$total==0L,
          validation_identity_counts('*','*','*','tblastx')$total==1L,
          validation_identity_counts('X','K',NA_character_,'tblastx')$total==0L)
cat('Masking validation regression checks passed.\n')
