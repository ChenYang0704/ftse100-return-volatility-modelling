# Run once from a fresh R session in the project root.
local({
  if (!file.exists("DESCRIPTION") || !file.exists("notebooks/05_forecast_evaluation.qmd"))
    stop("Open the FTSE project in RStudio and run this script from the project root.")
  if (file.exists("renv.lock")) {
    message("Existing lockfile preserved. Use renv::restore() for an existing project.")
    return(invisible(NULL))
  }
  if (file.exists(".Rprofile") || file.exists("renv/activate.R"))
    stop("Existing startup configuration found. Check it before initialising renv.")
  packages <- trimws(strsplit(read.dcf("DESCRIPTION")[1, "Imports"], ",")[[1]])
  missing <- setdiff(packages, rownames(installed.packages()))
  if (length(missing))
    install.packages(missing, repos = "https://cloud.r-project.org")
  versions <- vapply(packages, function(p) as.character(packageVersion(p)), "")
  renv::init(settings = list(snapshot.type = "explicit"), restart = FALSE)
  lock <- renv::lockfile_read("renv.lock")
  locked <- vapply(packages, function(p) {
    x <- lock$Packages[[p]]$Version
    if (is.null(x)) NA_character_ else as.character(package_version(x))
  }, "")
  if (!identical(versions, locked))
    stop("Some package versions differ. Review renv::status() before committing.")
  message("Recorded R ", lock$R$Version, " and ", length(lock$Packages),
          " packages in renv.lock. Restart R and run renv::status().")
})
