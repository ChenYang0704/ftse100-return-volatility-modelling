# Run from the project root with source("run_all.R") or Rscript run_all.R.
# A clean checkout downloads the data. To replace an existing snapshot,
# set options(ftse.refresh = TRUE) before sourcing, or use Rscript run_all.R --refresh.
local({
  run <- function() {
    root <- normalizePath(".", winslash = "/")
    ids <- c("00_data_acquisition", "01_eda", "02_stationarity",
             "03_mean_modelling", "04_volatility_modelling", "05_forecast_evaluation")
    files <- file.path("notebooks", paste0(ids, ".qmd"))
    raw <- "data/raw/ftse100_daily.csv"
    refresh <- isTRUE(getOption("ftse.refresh", FALSE)) ||
      "--refresh" %in% commandArgs(trailingOnly = TRUE) || !file.exists(raw)
    if (!all(file.exists(c(files, "renv.lock", "renv/activate.R", "DESCRIPTION"))))
      stop("Open the project root and check the six notebook files and renv.lock.")
    if (!requireNamespace("renv", quietly = TRUE) ||
        !isTRUE(renv::status()$synchronized))
      stop("Restore the project packages with renv::restore() and restart R.")

    exe <- if (.Platform$OS.type == "windows") "quarto.exe" else "quarto"
    paths <- c(unname(Sys.which("quarto")), file.path(Sys.getenv("RSTUDIO_QUARTO"), exe))
    cli <- paths[file.exists(paths)][1]
    if (is.na(cli)) stop("Quarto CLI missing. Check the RStudio Quarto installation.")

    # A separate build directory prevents old files from satisfying new checks.
    build <- tempfile("ftse-build-")
    dir.create(build)
    on.exit(unlink(build, recursive = TRUE), add = TRUE)
    dir.create(file.path(build, "notebooks"))
    if (!all(file.copy(files, file.path(build, "notebooks"))))
      stop("Could not stage the notebook sources.")
    if (!refresh) {
      dir.create(file.path(build, "data/raw"), recursive = TRUE)
      if (!file.copy(raw, file.path(build, raw))) stop("Could not stage the price file.")
    }

    # Pass the active project library to the R processes launched by Quarto.
    env <- c("RENV_PROJECT", "R_PROFILE_USER", "QUARTO_R")
    old_env <- Sys.getenv(env, unset = NA_character_)
    on.exit({
      Sys.unsetenv(env)
      keep <- old_env[!is.na(old_env)]
      if (length(keep)) do.call(Sys.setenv, as.list(keep))
    }, add = TRUE)
    Sys.setenv(RENV_PROJECT = root, R_PROFILE_USER = file.path(root, "renv", "activate.R"),
               QUARTO_R = file.path(R.home("bin"), if (.Platform$OS.type == "windows")
                 "Rscript.exe" else "Rscript"))

    expected <- list(raw, "data/processed/ftse_processed.rds",
      "data/processed/ftse_sample_split.rds",
      c("outputs/tables/03_arma_results.csv", "outputs/models/03_arma_candidates.rds"),
      c("outputs/models/04_selected_egarch21_student_fit.rds",
        "outputs/models/04_selected_egarch_student_fit.rds",
        "outputs/models/04_egarch31_student_fit.rds",
        "outputs/models/04_joint_arma_gjr_student_fits.rds",
        "outputs/tables/04_egarch_order_exploratory_hac_comparison.csv"),
      c("outputs/tables/05_conditional_mean_forecasts.csv",
        "outputs/tables/05_conditional_variance_forecasts.csv",
        "outputs/tables/05_volatility_forecast_accuracy.csv",
        "outputs/tables/05_expanded_volatility_hac_comparison.csv"))

    for (i in seq_along(files)) {
      if (i == 1L && !refresh) {
        message("[00] Using the saved price series. The download is skipped.")
      } else {
        message(sprintf("[%02d] Rendering %s", i - 1L, files[i]))
        status <- system2(cli, c("render", shQuote(file.path(build, files[i])),
                                 "--to", "html", "--execute"))
        if (status != 0L) stop("Render failed in ", files[i], ". Previous outputs retained.")
        expected[[i]] <- c(expected[[i]], sub("[.]qmd$", ".html", files[i]))
      }
      size <- file.size(file.path(build, expected[[i]]))
      if (anyNA(size) || any(size == 0)) stop("Missing or empty output from ", ids[i])
      if (i == 1L) {
        p <- read.csv(file.path(build, raw))
        stopifnot(identical(names(p), c("date", "price")), nrow(p) > 1,
                  all(diff(as.Date(p$date)) > 0), all(is.finite(p$price) & p$price > 0),
                  p$date[1] == "2006-01-03", tail(p$date, 1) == "2026-10-22")
      }
    }
    table_file <- function(name) read.csv(file.path(build, "outputs/tables", name))
    split <- readRDS(file.path(build, expected[[3]][1]))
    dates <- as.character(split$evaluation$date)
    means <- table_file("05_conditional_mean_forecasts.csv")
    vars <- table_file("05_conditional_variance_forecasts.csv")
    scores <- table_file("05_volatility_forecast_accuracy.csv")
    tests <- table_file("05_expanded_volatility_hac_comparison.csv")
    orders <- table_file("03_arma_results.csv")
    r <- 100 * diff(log(p$price))
    stopifnot(identical(c(as.character(split$estimation$date), dates), p$date[-1]),
              nrow(split$estimation) == floor(0.8 * length(r)),
              max(abs(r - c(split$estimation$log_return, split$evaluation$log_return))) < 1e-9,
              nrow(orders) == 36L, !anyDuplicated(orders$Model),
              identical(means$Date, dates), identical(vars$Date, dates),
              max(abs(vars$Actual_Return - split$evaluation$log_return)) < 1e-9,
              max(abs(means$Actual_Return - vars$Actual_Return)) < 1e-9,
              nrow(tests) == 18L, all(is.finite(tests$P_Value)))
    keys <- c(EGARCH21 = "EGARCH(2,1)", EGARCH11 = "EGARCH(1,1)",
              EGARCH31 = "EGARCH(3,1)", GJR = "GJR-GARCH(1,1)",
              sGARCH = "GARCH(1,1)", Constant = "Constant variance")
    stopifnot(nrow(scores) == length(keys), setequal(scores$Model, keys))
    for (key in names(keys)) {
      h <- vars[[paste0(key, "_Var")]]
      stopifnot(length(h) == length(dates), all(is.finite(h) & h > 0))
      delta <- vars$Actual_Return^2 - h
      check <- c(mean(abs(delta)), mean(delta^2), sqrt(mean(delta^2)),
                 mean(log(h) + vars$Actual_Return^2 / h))
      saved <- scores[scores$Model == keys[key], c("MAE", "MSE", "RMSE", "QLIKE")]
      stopifnot(max(abs(check - as.numeric(saved[1, ]))) < 1e-8)
    }

    # Publish only newly generated files. Leave unrelated project files alone.
    generated <- c(list.files(file.path(build, "outputs"), recursive = TRUE,
                              pattern = "^0[1-5]_.*[.](pdf|csv|rds)$", full.names = TRUE),
                   file.path(build, "data/processed", c("ftse_processed.rds", "ftse_sample_split.rds")),
                   file.path(build, sub("[.]qmd$", ".html", files[if (refresh) 1:6 else 2:6])),
                   if (refresh) file.path(build, raw))
    relative <- substring(generated, nchar(build) + 2L)
    backup <- file.path(build, "previous")
    old <- file.exists(relative)
    for (folder in unique(dirname(relative))) {
      dir.create(folder, recursive = TRUE, showWarnings = FALSE)
      dir.create(file.path(backup, folder), recursive = TRUE, showWarnings = FALSE)
    }
    if (any(old) && !all(file.copy(relative[old], file.path(backup, relative[old]))))
      stop("Could not back up existing files. No outputs were replaced.")
    complete <- FALSE
    on.exit({
      if (!complete) {
        if (any(old)) file.copy(file.path(backup, relative[old]), relative[old], overwrite = TRUE)
        if (any(!old)) unlink(relative[!old])
      }
    }, add = TRUE, after = FALSE)
    for (i in seq_along(generated)) {
      if (!file.copy(generated[i], relative[i], overwrite = TRUE))
        stop("Could not update ", relative[i], ". Close any open output files and retry.")
    }
    complete <- TRUE
    message(sprintf("Pipeline complete. %d estimation returns, %d forecast dates, %d files updated.",
                    nrow(split$estimation), length(dates), length(relative)))
    print(scores, row.names = FALSE, digits = 6)
    invisible(scores)
  }
  run()
})
