# Modelling and Forecasting FTSE 100 Returns and Volatility

**Koh Chen Yang** · [Research paper (PDF)](report/ftse100_return_volatility.pdf) · [Forecast evaluation](notebooks/05_forecast_evaluation.qmd) · [Reproduce the analysis](#reproduce-the-analysis)

How much can yesterday’s market moves tell us about tomorrow’s return and risk?

Across 1,051 trading days, the best return forecast reduced root mean squared error by just **0.09%** relative to forecasting zero. For variance, a zero-mean Student-t EGARCH(2,1) model reduced mean squared error by **36.10%** relative to constant variance. Its advantage over the simpler EGARCH(1,1) was **0.45%** and depended on a single trading day.

## How much did the second shock lag help?

![Cumulative reduction in squared variance forecast error for EGARCH(2,1). The gain over constant variance builds throughout the period. The comparison with EGARCH(1,1) turns positive in April 2025.](assets/cumulative-loss.png)

*Each line accumulates the benchmark’s squared forecast error minus that of EGARCH(2,1). Positive values favour EGARCH(2,1). The panels use different scales.*

EGARCH(2,1) beat constant variance on **881 of 1,051 days**. Its average advantage survived every single-day omission. Against EGARCH(1,1), omitting the forecast losses for **11 April 2025** alone reversed the ranking. This check kept the return history and subsequent forecasts intact.

## One-day variance forecasts

The estimation sample favoured EGARCH(2,1). During evaluation, EGARCH(3,1) had the lowest absolute and squared errors, while GJR-GARCH(1,1) had the lowest QLIKE. Lower values are better in every column.

| Model | MAE | MSE | QLIKE |
|:---|---:|---:|---:|
| EGARCH(3,1) | **0.60957** | **1.75883** | 0.22198 |
| EGARCH(2,1) | 0.61295 | 1.76889 | 0.22227 |
| EGARCH(1,1) | 0.61235 | 1.77696 | 0.21712 |
| GJR-GARCH(1,1) | 0.64055 | 1.82958 | **0.21645** |
| GARCH(1,1) | 0.63900 | 1.85250 | 0.25335 |
| Constant variance | 1.21984 | 2.76809 | 0.70776 |

Squared daily returns serve as a noisy proxy for variance. QLIKE penalises low variance forecasts particularly heavily when realised moves are large. Of 18 paired loss tests, only the three comparing EGARCH(2,1) with constant variance remained significant after Bonferroni adjustment.

## Research design

[Yahoo Finance](https://finance.yahoo.com/quote/%5EFTSE/history/) supplied 5,256 closing levels of the FTSE 100 price index (`^FTSE`) from 3 January 2006 to 22 October 2026. The analysis uses percentage log returns and excludes reinvested dividends.

- **Estimation** uses 4,204 returns through 24 August 2022. The study compares 36 ARMA specifications to identify predictable return components before modelling the variance of the remaining shocks.
- **Evaluation** uses 1,051 returns from 25 August 2022 onward. Each forecast uses information through the previous trading day. Coefficients stay fixed while new returns update the volatility estimate.
- **Interpretation** is exploratory because the evaluation period was inspected during model development. The period was also quieter than the estimation sample, which disadvantaged the fixed variance benchmark.

## Notebooks

| Quarto source | Research step |
|:---|:---|
| [00 · Data acquisition](notebooks/00_data_acquisition.qmd) | Download the fixed sample and handle missing closes. |
| [01 · Exploratory analysis](notebooks/01_eda.qmd) | Construct returns and examine volatility clustering. |
| [02 · Stationarity](notebooks/02_stationarity.qmd) | Split the sample chronologically and run ADF and KPSS tests. |
| [03 · Conditional mean](notebooks/03_mean_modelling.qmd) | Compare ARMA fits and test residuals for remaining dependence. |
| [04 · Conditional variance](notebooks/04_volatility_modelling.qmd) | Compare GARCH families, innovation distributions and EGARCH orders. |
| [05 · Forecast evaluation](notebooks/05_forecast_evaluation.qmd) | Check forecast timing, compare losses and assess sensitivity to individual dates. |

## Reproduce the analysis

Install [R](https://cran.r-project.org/) and the [Quarto CLI](https://quarto.org/docs/get-started/). From the repository root, run these commands in a terminal.

```sh
Rscript -e "renv::restore(prompt = FALSE)"
Rscript run_all.R
```

The first run requires internet access. The [pipeline](run_all.R) downloads prices when `data/raw/ftse100_daily.csv` is absent and reuses the saved series on subsequent runs. To replace it with a fresh download for the same dates, run `Rscript run_all.R --refresh`.

A successful run reports **4,204 estimation returns and 1,051 forecast dates**. Open the rendered HTML files in `notebooks/` or inspect the daily forecasts and loss comparisons in `outputs/tables/`. Historical data revisions and numerical optimisation can affect exact estimates.

To rebuild the [paper](report/ftse100_return_volatility.tex), run pdfLaTeX twice from `report/` after the pipeline generates the figures in `outputs/figures/`.
