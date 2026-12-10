# Runs natively at build time (shinystatic `port: prebuild:`), on the staged copy
# of the app in STAGE_DIR; the app's own repo is untouched.
#
# arrow has no WebAssembly build that loads in webR, and the app only uses it to
# read two parquet files. So the parquet files become .rds here, and the staged
# app.R reads those instead. It also loads only the tidyverse packages it uses
# (the tidyverse meta-package pulls in ~50 more, some of which can't work in a
# browser) and drops reactlog, a development tool. One more fix is below.
stage <- Sys.getenv("STAGE_DIR")
stopifnot(nzchar(stage), dir.exists(stage))

# arrow's default ALTREP columns would be saved as references to arrow, which
# webR can't load: read plain R vectors instead.
options(arrow.use_altrep = FALSE)
for (f in c("data", "sci_names")) {
  src <- file.path(stage, "data", paste0(f, ".parquet"))
  df <- as.data.frame(arrow::read_parquet(src))
  saveRDS(df, file.path(stage, "data", paste0(f, ".rds")), compress = "xz")
  unlink(src)
}
# The .rds files must load without arrow.
chk <- system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", "-e", shQuote(sprintf(
  'x <- readRDS("%s"); stopifnot(nrow(x) > 0, !"arrow" %%in%% loadedNamespaces())', file.path(stage, "data", "data.rds")))),
  stdout = TRUE, stderr = TRUE)
if (!is.null(attr(chk, "status"))) stop("prebuild: data.rds still needs arrow:\n", paste(chk, collapse = "\n"))

app_file <- file.path(stage, "app.R")
app <- readLines(app_file)
edit <- function(app, from, to) {
  hit <- grepl(from, app, fixed = TRUE)
  if (!any(hit)) stop("prebuild: app.R no longer contains: ", from)
  app[hit] <- to(app[hit])
  app
}
app <- edit(app, 'arrow::read_parquet("data/data.parquet")', function(x) sub('arrow::read_parquet("data/data.parquet")', 'readRDS("data/data.rds")', x, fixed = TRUE))
app <- edit(app, 'arrow::read_parquet("data/sci_names.parquet")', function(x) sub('arrow::read_parquet("data/sci_names.parquet")', 'readRDS("data/sci_names.rds")', x, fixed = TRUE))
app <- edit(app, "library(tidyverse)", function(x) "library(dplyr); library(tidyr); library(stringr)")
app <- edit(app, "library(reactlog)", function(x) "")
app <- edit(app, "reactlog_enable()", function(x) "")
# The markers come from leafletProxy(), which adds the cluster plugin at run time;
# under shinylive its scripts are requested before that path is served (404), so
# the plugin is put in the page from the start instead.
app <- edit(app, 'leafletOutput("map", width = "100%", height = "100%"),',
  function(x) paste0(x, "\n    leaflet:::markerClusterDependencies(),"))
writeLines(app, app_file)
