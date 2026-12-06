pkgname <- "LocAlignR"
source(file.path(R.home("share"), "R", "examples-header.R"))
options(warn = 1)
library('LocAlignR')

base::assign(".oldSearch", base::search(), pos = 'CheckExEnv')
base::assign(".old_wd", base::getwd(), pos = 'CheckExEnv')
cleanEx()
nameEx("localignr_utils")
### * localignr_utils

flush(stderr()); flush(stdout())

### Name: localignr_utils
### Title: LocAlignR Executable Discovery and Log Paths
### Aliases: localignr_find_tool localignr_log_dir localignr_log_file
### Keywords: utilities

### ** Examples

localignr_find_tool("blastp")
localignr_find_tool("diamond", "DIAMOND_BIN")

localignr_log_dir()
localignr_log_file()



### * <FOOTER>
###
cleanEx()
options(digits = 7L)
base::cat("Time elapsed: ", proc.time() - base::get("ptime", pos = 'CheckExEnv'),"\n")
grDevices::dev.off()
###
### Local variables: ***
### mode: outline-minor ***
### outline-regexp: "\\(> \\)?### [*]+" ***
### End: ***
quit('no')
