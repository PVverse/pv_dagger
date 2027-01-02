base <- pv_dag("D", "E", scenario = "non-causal")
confounded <- add_confounder(base, "C", "+", "+") |> add_measurement("C")
exact <- function(dag, ...) {
  unlist(lapply(unname(analyses(dag)), function(analysis) {
    unlist(by_stratum(analysis, exact_cells(analysis, dag_numbers(dag, ...)), exact_ror))
  }))
}

test_that("the exact odds ratio is the one calculated by hand", {
  # Only the effect, with and without errors in the records
  dag <- pv_dag("D", "E")
  expect_equal(exact(dag, effect = 3, recorded = 1, mistaken = 0), c("All reports" = 3))
  expect_lt(exact(dag, effect = 3), 3)
  expect_equal(unname(exact(dag)), 1)

  # A confounder that is there in 30%, and triples the odds of both
  p <- c(0.1, plogis(qlogis(0.1) + log(3)))
  w <- c(0.7, 0.3)
  by_hand <- sum(w * p^2) * sum(w * (1 - p)^2) / sum(w * p * (1 - p))^2
  result <- exact(
    restrict_to(confounded, "C*"),
    chance = c(C = 0.3), recorded = c(1, C = 0.5), mistaken = 0
  )
  expect_equal(result, c("All reports" = by_hand, Analysis = 1))
})

test_that("random numbers always give the direction that is listed", {
  set.seed(1)
  dags <- list(
    confounded,
    add_confounder(base, "C", "+", "-"),
    add_drug_competition(base, "D2"),
    add_event_competition(base, "E2"),
    add_background_dilution(base, "D3", "E3"),
    add_suspicion(base),
    add_notoriety(base),
    add_reporting_factor(base, "Year", "+", "-"),
    add_ascertainment(base, "drug"),
    add_misrecorded_indication(base, "I")
  )
  for (dag in dags) {
    rors <- explore_bias(dag, times = 20)$`All reports`
    expect_true(all(if (unique(bias_paths(dag)$bias) == "positive") rors > 1 else rors < 1))
  }
  for (selected_when in c("either", "both")) {
    for (event in c("+", "-")) {
      dag <- add_collider(base, "F", "+", event, selected_when = selected_when)
      rors <- explore_bias(dag, times = 20)
      expect_equal(rors$`All reports`, rep(1, 20))
      expect_true(all(if (bias_paths(dag)$bias == "positive") rors$Analysis > 1 else rors$Analysis < 1))
    }
  }
})

test_that("excluding a collider where either cause is enough can go both ways", {
  dag <- add_collider(base, "F", "+", "+") |> exclude("F")
  expect_lt(exact(dag, overlap = 0)[["Analysis"]], 1)
  expect_gt(exact(dag, overlap = 1)[["Analysis"]], 1)
})

test_that("the reports from before the attention are free from notoriety bias", {
  dag <- add_notoriety(base)
  expect_equal(exact(exclude(dag, "Notoriety"))[["Analysis"]], 1)
  expect_gt(exact(condition_on(dag, "Notoriety"))[["Analysis"]], 1.5)
})

test_that("simulated reports agree with the exact odds ratio", {
  skip_if_not_installed("pvda")
  set.seed(1)
  dag <- add_confounder(pv_dag("D", "E"), "C", "+", "+") |>
    add_measurement("C") |>
    add_drug_competition("D2") |>
    add_notoriety()
  analyses <- list(
    dag |> restrict_to("C*") |> exclude("D2*"),
    adjust_for(dag, "C*"),
    stratify_by(dag, "C*")
  )
  for (analysis in analyses) {
    result <- compare_ror(analysis, n = 5e5, effect = 2, strength = 4)
    error <- log(result$upper / result$lower) / (2 * qnorm(0.975))
    expect_true(all(abs(log(result$ror / result$exact)) < 4 * error))
  }
  expect_equal(rownames(result), c("All reports", "Analysis, with C*", "Analysis, without C*"))
  expect_equal(rownames(compare_ror(dag, n = 1e4)), "All reports")
})

test_that("only the reports conditioned on are returned", {
  set.seed(1)
  dag <- add_drug_competition(confounded, "D2")
  reports <- simulate_reports(dag |> restrict_to("C*") |> exclude("D2*"), n = 2000)
  expect_setequal(names(reports), setdiff(dag$nodes$name, c("Rd", "Re")))
  expect_true(all(reports$`C*`) && !any(reports$`D2*`))
  expect_setequal(simulate_reports(stratify_by(dag, "C*"), n = 2000)$`C*`, c(TRUE, FALSE))

  prompted <- simulate_reports(add_notoriety(base), n = 20000)
  prompted <- prompted[prompted$`Prompted report`, ]
  expect_gt(nrow(prompted), 0)
  expect_true(all(prompted$`D*` & prompted$`E*` & prompted$Notoriety))
})

test_that("a composite is there if any of its records is", {
  set.seed(1)
  dag <- add_surrogate(confounded, "L", of = "C") |> add_composite("Any", of = c("C*", "L*"))
  reports <- simulate_reports(dag, n = 2000)
  expect_equal(reports$Any, reports$`C*` | reports$`L*`)
})

test_that("records with an informative absence have no errors by default", {
  dag <- add_confounder(base, "Sex", "+", "-") |> add_measurement("Sex", absence = "informative")
  reports <- simulate_reports(dag, n = 2000)
  expect_equal(reports$`Sex*`, reports$Sex)
  expect_equal(dag_numbers(dag, recorded = c(Sex = 0.9))$recorded, c(D = 0.8, E = 0.8, Sex = 0.9))
})

test_that("arrows without a sign need a strength, or are drawn in both directions", {
  dag <- add_confounder(base, "Sex", drug = "+")
  expect_error(simulate_reports(dag), "no sign.*Sex -> E")
  expect_lt(exact(dag, strength = c("Sex -> E" = 0.5)), 1)
  set.seed(1)
  expect_equal(range(sign(log(explore_bias(dag, times = 20)$`All reports`))), c(-1, 1))
})

test_that("explore_bias() returns the numbers drawn, other than those known", {
  set.seed(1)
  results <- explore_bias(restrict_to(confounded, "C*"), times = 3, chance = c(C = 0.3))
  expect_equal(nrow(results), 3)
  expect_equal(names(results)[1:2], c("All reports", "Analysis"))
  expect_true(all(c("chance.D", "strength.C -> E", "recorded.C") %in% names(results)))
  expect_false(any(c("chance.C", "overlap") %in% names(results)))
})

test_that("wrong numbers give an error", {
  expect_error(simulate_reports(base, effect = 2), "must be 1")
  expect_error(simulate_reports(pv_dag("D", "E"), effect = 0), "above 0")
  expect_error(simulate_reports(base, chance = 2), "between 0 and 1")
  expect_error(simulate_reports(base, chance = c(Age = 0.1)), "not used for: Age")
  expect_error(simulate_reports(base, chance = c(0.1, 0.2)), "only one value")
  expect_error(simulate_reports(confounded, strength = 0.5), "1 or more")
  expect_error(simulate_reports(base, overlap = 2), "overlap")
  expect_error(explore_bias(base, chance = 0.1), "must have names")
  expect_error(explore_bias(base, chance_range = 0.1), "two numbers")
})
