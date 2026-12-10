# Ported for the browser (shinystatic overlay).
#
# funtangle downloads package sources from CRAN (cloud.r-project.org by default).
# CRAN's servers send no CORS headers, so a web page can't read from them.
# cran.r-universe.dev mirrors CRAN and does send them, so the search box and the
# source downloads go there instead. Checked 2026-12-05: its PACKAGES index and
# tarballs load from webR in Chrome.
library(funtangle)
options(funtangle.repos = "https://cran.r-universe.dev")
funtangle::funtangle_app()
