
<!-- README.md is generated from README.Rmd. Please edit that file -->

# PVdagger <img src="man/figures/logo.png" align="right" height="139" alt="PVdagger logo" />

<!-- badges: start -->

[![R-CMD-check](https://github.com/PVverse/PVdagger/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/PVverse/PVdagger/actions/workflows/R-CMD-check.yaml)
<!-- badges: end -->

The goal of PVdagger is to support the visualization and sharing of
causal assumptions in pharmacovigilance, using Directed Acyclic Graphs
(DAGs).

You say what you assume about a drug, an event and the way they are
reported. PVdagger draws it, lists the biases that follow from it and
their direction, and shows what different analyses could do about them.

## Installation

You can install the development version of PVdagger from
[GitHub](https://github.com/) with:

``` r
# install.packages("pak")
pak::pak("PVverse/PVdagger")
```

## Example

Does aripiprazole cause impulsivity? Start from this question, and add
one assumption at a time:

- Bipolar disorder is a reason to take aripiprazole, and can itself
  cause impulsivity. It is often not recorded, but the use of lithium
  can stand for it.
- After a warning by the FDA, the drug and the event are reported
  together more.
- Dopamine agonists also cause impulsivity, and make it more common in
  the other reports.

``` r
library(PVdagger)

dag <- pv_dag("Aripiprazole", "Impulsivity") |>
  add_confounder("Bipolar disorder", drug = "+", event = "+") |>
  add_measurement("Bipolar disorder") |>
  add_surrogate("Lithium", of = "Bipolar disorder") |>
  add_notoriety("FDA warning") |>
  add_drug_competition("Dopamine agonists")

plot(dag, legend = TRUE)
```

<img src="man/figures/README-example-1.png" alt="DAG of aripiprazole and impulsivity, with confounding by bipolar disorder and lithium as its surrogate, notoriety bias from an FDA warning, and competition by dopamine agonists. Arrows are red for positive bias and blue for negative bias." width="100%" />

Names with a `*` are what is recorded, which can differ from what
happened. `bias_paths()` lists the biases:

``` r
bias_paths(dag)
#>                                                                                                           path
#> 1                                                                   Aripiprazole* -> Suspicion <- Impulsivity*
#> 2                                                             Aripiprazole* <- Prompted report -> Impulsivity*
#> 3                             Aripiprazole* <- Aripiprazole <- Bipolar disorder -> Impulsivity -> Impulsivity*
#> 4 Aripiprazole* -> Any drug reported <- Dopamine agonists* <- Dopamine agonists -> Impulsivity -> Impulsivity*
#>       bias note
#> 1 positive     
#> 2 positive     
#> 3 positive     
#> 4 negative
```

An analysis can now be added to the DAG. Here, only the reports with a
record of bipolar disorder or lithium are kept, those with dopamine
agonists are excluded, and the analysis is limited to the time before
the warning:

``` r
analysis <- dag |>
  add_composite("Disorder or lithium", of = c("Bipolar disorder*", "Lithium*")) |>
  restrict_to("Disorder or lithium") |>
  exclude("Dopamine agonists*") |>
  exclude("FDA warning")

plot(analysis)
```

<img src="man/figures/README-analysis-1.png" alt="The same DAG, where the record of bipolar disorder or lithium is marked as only with, the record of dopamine agonists as only without, and the FDA warning as only without. The arrows from bipolar disorder, suspicion and prompted reports are still red." width="100%" />

``` r
bias_paths(analysis)
#>                                                                               path     bias
#> 1                                       Aripiprazole* -> Suspicion <- Impulsivity* positive
#> 2                                 Aripiprazole* <- Prompted report -> Impulsivity* positive
#> 3 Aripiprazole* <- Aripiprazole <- Bipolar disorder -> Impulsivity -> Impulsivity* positive
#>                                                                                                                                                                                        note
#> 1                                                                                                                               closed only if FDA warning is the only reason for Suspicion
#> 2                                                                                                                         closed only if FDA warning is the only reason for Prompted report
#> 3 closed only if Bipolar disorder* is always true and Lithium is specific to Bipolar disorder and Lithium* is always true, and details such as severity or dose do not differ with the drug
```

Confounding by bipolar disorder and the effects of the warning are still
listed, with what would be needed to remove them. Reports are often
incomplete or wrong, so conditioning on what they record can reduce a
bias, but is never certain to remove it.

This example is simplified from [Fusaroli et
al.](https://doi.org/10.1007/s40264-025-01628-4), which explains the
method. The warning is drawn differently from the paper, but addressed
in the same way: see `?add_notoriety`.

## What you can add

| To | Use |
|----|----|
| Start from the causal question | `pv_dag()` |
| Add causal structures | `add_confounder()`, `add_collider()`, `add_mediator()` |
| Say how variables are recorded | `add_measurement()`, `add_surrogate()`, `add_composite()` |
| Add biases from the other reports | `add_drug_competition()`, `add_event_competition()`, `add_background_dilution()` |
| Add biases from how reports are made | `add_notoriety()`, `add_reporting_factor()`, `add_ascertainment()`, `add_suspicion()`, `add_misrecorded_indication()` |
| Add anything else | `add_variable()`, `add_arrow()` |
| Describe the analysis | `restrict_to()`, `exclude()`, `stratify_by()`, `adjust_for()`, `condition_on()` |
| See the result | `plot()`, `bias_paths()` |
| Try how large a bias could be | `simulate_reports()`, `compare_ror()`, `explore_bias()` |

## Common DAGs in one call

`create_dag()` draws the most common structures in one call. It does not
list the biases.

``` r
create_dag("D", "E",
  scenario = "non-causal", add_measurements = TRUE,
  notoriety_bias = "Notoriety", drug_competition_bias = "D2",
  event_competition_bias = "E2",
  background_dilution = list(drug = "D3", event = "E3")
)
```

<img src="man/figures/README-create_dag-1.png" alt="DAG of a drug D and an event E with no causal effect, with notoriety bias, drug competition, event competition and background dilution." width="50%" />
