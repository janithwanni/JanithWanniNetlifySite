# Runs natively at build time (shinystatic `port: prebuild:`), on the staged copy
# of the app in STAGE_DIR; the app's own repo is untouched.
#
# 1. arrow has no WebAssembly build that loads in webR, and the app only uses it
#    to read two parquet files. They become .rds here, read as plain R vectors
#    (arrow's default ALTREP columns would still need arrow to load), and the
#    staged app.R reads those instead.
# 2. The map's markers come from leafletProxy(), which adds the marker-cluster
#    plugin at run time; under shinylive its scripts are requested before that
#    path is served (404), so the plugin is put in the page from the start.
#
# Each edit stops the build if its target text is gone, so upstream changes
# can't slip past silently.
stage <- Sys.getenv("STAGE_DIR")
stopifnot(nzchar(stage), dir.exists(stage))

options(arrow.use_altrep = FALSE)
files <- c("poland_occurences", "poland_species_imgs")
for (f in files) {
  src <- file.path(stage, "data", paste0(f, ".parquet"))
  df <- as.data.frame(arrow::read_parquet(src))
  saveRDS(df, file.path(stage, "data", paste0(f, ".rds")), compress = "xz")
  unlink(src)
}
chk <- system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", "-e", shQuote(sprintf(
  'x <- readRDS("%s"); stopifnot(nrow(x) > 0, !"arrow" %%in%% loadedNamespaces())',
  file.path(stage, "data", "poland_occurences.rds")))), stdout = TRUE, stderr = TRUE)
if (!is.null(attr(chk, "status"))) stop("prebuild: the .rds still needs arrow:\n", paste(chk, collapse = "\n"))

edit_file <- function(path, from, to) {
  x <- readLines(path)
  hit <- grepl(from, x, fixed = TRUE)
  if (!any(hit)) stop("prebuild: ", basename(path), " no longer contains: ", from)
  x[hit] <- to(x[hit])
  writeLines(x, path)
}
app <- file.path(stage, "app.R")
for (f in files) {
  from <- sprintf('arrow::read_parquet("data/%s.parquet")', f)
  edit_file(app, from, function(x) sub(from, sprintf('readRDS("data/%s.rds")', f), x, fixed = TRUE))
}
edit_file(file.path(stage, "R", "module_map.R"), 'leaflet::leafletOutput(ns("map"),height="450px")',
  function(x) paste0(x, ",\n    leaflet:::markerClusterDependencies()"))
