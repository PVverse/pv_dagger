#' Simulate reports from a DAG
#'
#' Draws people at random from the assumptions in the DAG, and returns the reports
#' that they make. The DAG only has directions, so the numbers come from the
#' arguments. **The defaults are invented.** The results show what a bias can do with
#' these numbers, not how large it is in a real database.
#'
#' Every variable is yes or no:
#' * A variable has its `chance` if none of its causes is there. Each cause multiplies
#'   the odds by its `strength` if its arrow is "+", or divides them if it is "-".
#' * A record, such as "Age*", is there in a share `recorded` of those who have the
#'   variable, and `mistaken` of those who do not. If its absence is "informative"
#'   (see [add_measurement()]), there are no errors by default. Other arrows to the
#'   record change its odds.
#' * A composite is there if any of its records is.
#' * For a collider where "both" causes are needed, such as suspicion, the odds of
#'   selection increase only if all its causes push towards it. If "either" is enough,
#'   `overlap` says how much the second cause adds to the first.
#' * A report always has a drug and an event. Those without any in the DAG can have
#'   others, with the `chance` of "Rd" and "Re", which is 0.5 by default.
#' * With [add_notoriety()], a "Prompted report" only exists with the attention, with a
#'   chance of 0.01 by default, and always mentions both the drug and the event.
#'
#' Only the reports that are conditioned on are kept: those with the variable, or
#' without it after [exclude()]. After [stratify_by()] and [adjust_for()] all are kept.
#'
#' @param dag A DAG created with [pv_dag()]. Each arrow needs a "+" or "-", or its
#'   `strength`.
#' @param n Number of people. Only some of them are reported.
#' @param effect Odds ratio of the effect of the drug on the event, other than through
#'   the mediators in the DAG: 1 is no effect.
#' @param chance,strength,recorded,mistaken Numeric. One value for all, values with
#'   names for some of them, or both, such as `chance = c(0.1, Age = 0.3)`. The names
#'   are those of the variables or, for `strength`, of the arrows, such as
#'   "Age -> Bleeding". A `strength` is an odds ratio. If its arrow has a sign, it must
#'   be 1 or more, as the sign gives the direction.
#' @param overlap Number from 0, where the second cause of a selection adds as much as
#'   the first, to 1, where it adds nothing.
#'
#' @return A data frame with one row per report and one logical column per variable.
#' @seealso [compare_ror()] to compare the result with the biases in the DAG, and
#'   [explore_bias()] to try many values.
#' @export
#'
#' @examples
#' dag <- pv_dag("Drug A", "Bleeding") |>
#'   add_confounder("Age", drug = "+", event = "+") |>
#'   add_measurement("Age")
#' reports <- simulate_reports(dag, n = 1000, chance = c(Age = 0.3))
#' head(reports)
#' table(reports[c("Drug A*", "Bleeding*")])
simulate_reports <- function(dag, n = 1e5, effect = 1, chance = 0.1, strength = 3,
                             recorded = 0.8, mistaken = 0.01, overlap = 0.5) {
  numbers <- dag_numbers(dag, effect, chance, strength, recorded, mistaken, overlap)
  values <- list()
  for (name in causal_order(dag)) {
    values[[name]] <- stats::runif(n) < chance_of(dag, name, values, numbers, n)
  }
  keep <- rep(TRUE, n)
  for (name in selected_on(dag)) {
    keep <- keep & values[[name]] == wanted(dag, name)
  }
  shown <- setdiff(dag$nodes$name, c("Rd", "Re"))
  reports <- as.data.frame(values[shown], optional = TRUE)[keep, , drop = FALSE]
  names(reports) <- shown
  rownames(reports) <- NULL
  reports
}

#' Compare the biases in a DAG with a simulated analysis
#'
#' Simulates reports (see [simulate_reports()]) and gives the reporting odds ratio (ROR)
#' of all of them, and that of the analysis in the DAG, next to the direction of the
#' biases listed by [bias_paths()].
#'
#' The analysis is what the DAG conditions on, other than the reporting process itself,
#' such as suspicion. After [stratify_by()] there is one result for each stratum, and
#' after [adjust_for()] a Mantel-Haenszel odds ratio.
#'
#' The `exact` odds ratio is calculated from the same numbers as if there were infinitely
#' many reports. The difference from `ror` is due to chance, and the difference from
#' `effect` is due to the biases, and to errors in the records, which make an effect look
#' smaller. They can also differ a little because the odds ratio of everyone is not an
#' average of those of subgroups.
#'
#' @inheritParams simulate_reports
#' @param ... Other arguments of [simulate_reports()], such as `chance` and `strength`.
#'
#' @return A data frame with one row for all the reports and, if the DAG has an analysis,
#'   one for each of its results: the `bias` listed ("none", "positive", "negative" or
#'   "unclear", also if there are several in different directions), the `effect`, the
#'   number of `cases`, and the `ror` with its 95% confidence interval (`lower`, `upper`)
#'   and `exact` value.
#' @export
#'
#' @examplesIf requireNamespace("pvda", quietly = TRUE)
#' pv_dag("Drug A", "Bleeding") |>
#'   add_confounder("Age", drug = "+", event = "+") |>
#'   add_measurement("Age") |>
#'   restrict_to("Age*") |>
#'   compare_ror(n = 10000, strength = 5)
compare_ror <- function(dag, n = 1e5, effect = 1, ...) {
  if (!requireNamespace("pvda", quietly = TRUE)) {
    stop("`compare_ror()` needs the pvda package: install.packages(\"pvda\").", call. = FALSE)
  }
  numbers <- dag_numbers(dag, effect, ...)
  results <- lapply(analyses(dag), function(analysis) {
    reports <- simulate_reports(analysis, n, effect, ...)
    reports$.weight <- rep(1, nrow(reports))
    simulated <- by_stratum(analysis, reports, ror_with_interval)
    exact <- by_stratum(analysis, exact_cells(analysis, numbers), exact_ror)
    directions <- unique(bias_paths(analysis)$bias)
    data.frame(
      bias = if (length(directions) == 0) "none" else if (length(directions) == 1) directions else "unclear",
      effect = effect, do.call(rbind, simulated), exact = unlist(exact),
      row.names = names(exact)
    )
  })
  do.call(rbind, unname(results))
}

#' Explore how large a bias could be
#'
#' A DAG does not say how large a bias is. This function tries many combinations of
#' numbers, drawn at random, and calculates the exact reporting odds ratio for each, as if
#' there were infinitely many reports. Use it to ask whether the biases in the DAG could
#' be enough to explain a signal, and which assumptions this depends on.
#'
#' **The shares of the results are not probabilities.** They depend on the ranges, which
#' are wide and invented. That a bias *can* reach a value, or hardly ever does, is more
#' informative than how often it does. Give the numbers that you know, such as how common
#' an indication is, and narrow the ranges of the others.
#'
#' All the numbers are drawn so that each order of magnitude is as likely (log-uniform),
#' apart from `recorded` and `overlap`, which are uniform. See [simulate_reports()] for
#' what they mean. The direction of an arrow without a sign is drawn too.
#'
#' @inheritParams simulate_reports
#' @param times Number of combinations to try.
#' @param chance,strength,recorded,mistaken Numeric, with names: the values that are
#'   known, as in [simulate_reports()]. The others are drawn.
#' @param chance_range,strength_range,recorded_range,mistaken_range,overlap_range The
#'   lowest and highest values to draw. Prompted reports are drawn from a tenth of
#'   `chance_range`.
#'
#' @return A data frame with one row per combination. The first columns are the odds
#'   ratios of "All reports" and, if the DAG has an analysis, of its results (see
#'   [compare_ror()]). The others are the numbers drawn. An odds ratio is `NaN` if it
#'   cannot be calculated.
#' @export
#'
#' @examples
#' set.seed(1)
#' results <- pv_dag("Drug A", "Bleeding") |>
#'   add_confounder("Age", drug = "+", event = "+") |>
#'   add_measurement("Age") |>
#'   restrict_to("Age*") |>
#'   explore_bias(times = 50, chance = c(Age = 0.3))
#'
#' # How large is the bias, before and after restricting?
#' summary(results[c("All reports", "Analysis")])
#'
#' # Could it explain an odds ratio of 2?
#' mean(results$`All reports` >= 2)
#'
#' # What does it depend on?
#' cor(results, method = "spearman")[, "All reports"]
explore_bias <- function(dag, times = 200, effect = 1,
                         chance = NULL, strength = NULL, recorded = NULL, mistaken = NULL,
                         chance_range = c(0.01, 0.5), strength_range = c(1.5, 10),
                         recorded_range = c(0.3, 1), mistaken_range = c(0.001, 0.05),
                         overlap_range = c(0, 1)) {
  ranges <- list(chance_range, strength_range, recorded_range, mistaken_range, overlap_range)
  if (!all(vapply(ranges, function(x) is.numeric(x) && length(x) == 2 && !anyNA(x) && x[1] <= x[2], logical(1)))) {
    stop("Each range must be two numbers, the lowest and the highest.", call. = FALSE)
  }
  known <- list(chance = chance, strength = strength, recorded = recorded, mistaken = mistaken)
  for (argument in names(known)) {
    given <- known[[argument]]
    if (length(given) && (is.null(names(given)) || any(names(given) == ""))) {
      stop("`", argument, "` must have names. To change what is drawn, use `", argument, "_range`.", call. = FALSE)
    }
  }
  uniform <- function(names, range) {
    stats::setNames(stats::runif(length(names), range[1], range[2]), names)
  }
  log_uniform <- function(names, range) exp(uniform(names, log(range)))
  fill <- function(known, drawn) c(known, drawn[setdiff(names(drawn), names(known))])

  needed <- number_names(dag)
  arrows <- dag$edges[match(needed$strength, arrow_names(dag)), ]
  unsigned <- needed$strength[!arrows$sign %in% c("+", "-")]
  prompted <- intersect(needed$chance, "Prompted report")
  plans <- analyses(dag)

  rows <- lapply(seq_len(times), function(i) {
    drawn_chance <- c(
      log_uniform(setdiff(needed$chance, prompted), chance_range),
      log_uniform(prompted, chance_range / 10)
    )
    drawn_strength <- log_uniform(needed$strength, strength_range)
    flip <- unsigned[stats::runif(length(unsigned)) < 0.5]
    drawn_strength[flip] <- 1 / drawn_strength[flip]
    drawn <- list(
      chance = fill(chance, drawn_chance),
      strength = fill(strength, drawn_strength),
      recorded = fill(recorded, uniform(needed$recorded, recorded_range)),
      mistaken = fill(mistaken, log_uniform(needed$recorded, mistaken_range)),
      overlap = stats::runif(1, overlap_range[1], overlap_range[2])
    )
    numbers <- do.call(dag_numbers, c(list(dag, effect), drawn))
    rors <- lapply(unname(plans), function(analysis) {
      unlist(by_stratum(analysis, exact_cells(analysis, numbers), exact_ror))
    })
    if (!needed$overlap) drawn$overlap <- NULL
    shown <- Map(function(values, known) values[setdiff(names(values), names(known))], drawn[names(known)], known)
    as.data.frame(as.list(c(unlist(rors), unlist(shown), overlap = drawn$overlap)), optional = TRUE)
  })
  do.call(rbind, rows)
}

# The model -------------------------------------------------------------------

arrow_names <- function(dag) paste(dag$edges$from, "->", dag$edges$to)

# The variable that a record measures, if it is one
measured_by <- function(dag, name) {
  variable <- sub("\\*$", "", name)
  if (any(dag$edges$from == variable & dag$edges$to == name) && variable != name) variable else character()
}

is_composite <- function(dag, name) {
  dag$nodes$role[dag$nodes$name == name] == "measurement" && !identical(combined_records(dag, name), name)
}

ancestors <- function(dag, names) {
  while (length(more <- setdiff(dag$edges$from[dag$edges$to %in% names], names))) {
    names <- c(names, more)
  }
  names
}

# A selection is a collider that is conditioned on, directly or through a consequence, and
# does not affect the drug, the event or their records. Elsewhere the causes just add up
is_selection <- function(dag, name) {
  conditioned <- setdiff(dag$nodes$name[dag$nodes$conditioned], c("Rd", "Re"))
  sum(dag$edges$to == name) > 1 && !is_composite(dag, name) && !length(measured_by(dag, name)) &&
    name %in% ancestors(dag, conditioned) &&
    !name %in% ancestors(dag, paste0(c(dag$drug, dag$event), "*"))
}

# Which numbers a DAG needs
number_names <- function(dag) {
  nodes <- dag$nodes
  measures <- vapply(nodes$name, function(name) length(measured_by(dag, name)) > 0, logical(1))
  composite <- vapply(nodes$name, is_composite, logical(1), dag = dag)
  selection <- vapply(nodes$name, is_selection, logical(1), dag = dag)
  edges <- dag$edges
  fixed <- edges$to %in% c("Rd", "Re", "Prompted report", nodes$name[composite]) |
    edges$from == "Prompted report" |
    (edges$from == dag$drug & edges$to == dag$event) |
    paste0(edges$from, "*") == edges$to
  list(
    chance = nodes$name[!measures & !composite],
    strength = arrow_names(dag)[!fixed],
    measured = sub("\\*$", "", nodes$name[measures]),
    # Those without errors by default are left out
    recorded = sub("\\*$", "", nodes$name[measures & nodes$absence == "ambiguous"]),
    overlap = any(selection & nodes$selected_when == "either")
  )
}

# One number for each of `names`: `given` can have one value for all, and others with names
fill_numbers <- function(given, names, default, argument, highest = 1) {
  if (!is.numeric(given) || anyNA(given) || any(given < 0 | given > highest)) {
    stop("`", argument, "` must be numbers between 0 and ", highest, ".", call. = FALSE)
  }
  labels <- if (is.null(names(given))) rep("", length(given)) else names(given)
  unknown <- setdiff(labels, c(names, ""))
  if (length(unknown)) {
    stop("`", argument, "` is not used for: ", toString(unknown), ".", call. = FALSE)
  }
  if (sum(labels == "") > 1) {
    stop("`", argument, "` can have only one value without a name.", call. = FALSE)
  }
  if (any(labels == "")) default <- given[labels == ""]
  numbers <- stats::setNames(rep(unname(default), length(names)), names)
  numbers[labels[labels != ""]] <- given[labels != ""]
  numbers
}

# Check the numbers and give one to each variable and arrow
dag_numbers <- function(dag, effect = 1, chance = 0.1, strength = 3, recorded = 0.8,
                        mistaken = 0.01, overlap = 0.5) {
  if (!is.numeric(effect) || length(effect) != 1 || !is.finite(effect) || effect <= 0) {
    stop("`effect` must be a number above 0.", call. = FALSE)
  }
  if (effect != 1 && !any(dag$edges$from == dag$drug & dag$edges$to == dag$event)) {
    stop("The DAG has no arrow from the drug to the event, so `effect` must be 1.", call. = FALSE)
  }
  if (!is.numeric(overlap) || length(overlap) != 1 || is.na(overlap) || overlap < 0 || overlap > 1) {
    stop("`overlap` must be a number between 0 and 1.", call. = FALSE)
  }
  needed <- number_names(dag)

  chances <- fill_numbers(chance, needed$chance, 0.1, "chance")
  # The value for all is not for these, as they are not ordinary variables
  special <- c(Rd = 0.5, Re = 0.5, "Prompted report" = 0.01)
  special <- special[setdiff(intersect(names(special), needed$chance), names(chance))]
  chances[names(special)] <- special

  strengths <- fill_numbers(strength, needed$strength, 3, "strength", highest = Inf)
  signs <- dag$edges$sign[match(needed$strength, arrow_names(dag))]
  signed <- signs %in% c("+", "-")
  missing <- needed$strength[!signed & !needed$strength %in% names(strength)]
  if (length(missing)) {
    stop("These arrows have no sign, so give their `strength`: ", toString(missing), ".", call. = FALSE)
  }
  if (any(strengths[signed] < 1)) {
    stop("The `strength` of an arrow with a sign must be 1 or more: the sign gives the direction.", call. = FALSE)
  }
  if (any(strengths == 0 | strengths == Inf)) {
    stop("`strength` must be above 0, and finite.", call. = FALSE)
  }

  recorded_all <- fill_numbers(recorded, needed$measured, 0.8, "recorded")
  mistaken_all <- fill_numbers(mistaken, needed$measured, 0.01, "mistaken")
  reliable <- setdiff(needed$measured, needed$recorded)
  recorded_all[setdiff(reliable, names(recorded))] <- 1
  mistaken_all[setdiff(reliable, names(mistaken))] <- 0

  list(
    effect = effect, chance = chances,
    log_strength = log(strengths) * ifelse(signs == "-", -1, 1),
    recorded = recorded_all, mistaken = mistaken_all, overlap = overlap
  )
}

# The chance of a variable for each row of `values`, which has its causes
chance_of <- function(dag, name, values, numbers, rows) {
  causes <- dag$edges[dag$edges$to == name, ]
  any_cause <- function(names) Reduce(`|`, values[names], rep(FALSE, rows))

  if (is_composite(dag, name)) {
    return(as.numeric(any_cause(causes$from)))
  }
  if (name %in% c("Rd", "Re")) {
    return(ifelse(any_cause(causes$from), 1, numbers$chance[[name]]))
  }
  if (name == "Prompted report" && nrow(causes)) {
    return(numbers$chance[[name]] * any_cause(causes$from))
  }

  measured <- measured_by(dag, name)
  start <- if (length(measured)) {
    ifelse(values[[measured]], numbers$recorded[[measured]], numbers$mistaken[[measured]])
  } else {
    rep(numbers$chance[[name]], rows)
  }
  prompted <- "Prompted report" %in% causes$from
  causes <- causes[!causes$from %in% c(measured, "Prompted report"), ]
  size <- function(from) {
    if (from == dag$drug && name == dag$event) log(numbers$effect) else numbers$log_strength[[paste(from, "->", name)]]
  }
  sizes <- vapply(causes$from, size, numeric(1))

  change <- rep(0, rows)
  if (is_selection(dag, name)) {
    # Whether each cause pushes towards the selection: by being there, or not
    pushes <- lapply(seq_along(sizes), function(i) values[[causes$from[i]]] == (sizes[i] > 0))
    amounts <- Map(`*`, pushes, abs(sizes))
    strongest <- do.call(pmax, unname(amounts))
    together <- Reduce(`+`, amounts)
    change <- if (dag$nodes$selected_when[dag$nodes$name == name] == "both") {
      ifelse(Reduce(`&`, pushes), strongest, 0)
    } else {
      numbers$overlap * strongest + (1 - numbers$overlap) * together
    }
  } else {
    for (i in seq_along(sizes)) change <- change + values[[causes$from[i]]] * sizes[i]
  }
  result <- stats::plogis(stats::qlogis(start) + change)
  if (prompted) ifelse(values[["Prompted report"]], 1, result) else result
}

# Each variable after its causes, and as late as possible
causal_order <- function(dag, names = dag$nodes$name) {
  order <- character()
  visit <- function(name) {
    if (name %in% order) return(invisible())
    for (cause in dag$edges$from[dag$edges$to == name]) visit(cause)
    order <<- c(order, name)
  }
  for (name in names) visit(name)
  order
}

# Conditioning ----------------------------------------------------------------

stratified_by <- function(dag, method) {
  dag$nodes$name[dag$nodes$conditioned & dag$nodes$method == method]
}

selected_on <- function(dag) {
  setdiff(dag$nodes$name[dag$nodes$conditioned], c(stratified_by(dag, "stratify"), stratified_by(dag, "adjust")))
}

wanted <- function(dag, name) dag$nodes$method[dag$nodes$name == name] != "exclude"

# The DAG without its analysis and, if there is one, with it. What decides which reports
# are made, such as suspicion, is not part of the analysis
analyses <- function(dag) {
  nodes <- dag$nodes
  reporting <- nodes$role == "reporting" & nodes$method == "" &
    nodes$name %in% dag$edges$to & !nodes$name %in% dag$edges$from
  all <- dag
  all$nodes$conditioned <- nodes$conditioned & reporting
  all$nodes$method[!all$nodes$conditioned] <- ""
  if (identical(all$nodes$conditioned, nodes$conditioned)) {
    list("All reports" = all)
  } else {
    list("All reports" = all, Analysis = dag)
  }
}

# The share of reports with each combination of the records of the drug and the event, and
# of the variables to stratify by or adjust for. A variable is dropped, by adding up its
# values, as soon as nothing depends on it
exact_cells <- function(dag, numbers) {
  result <- c(
    paste0(c(dag$drug, dag$event), "*"), stratified_by(dag, "stratify"), stratified_by(dag, "adjust")
  )
  order <- causal_order(dag, c(result, selected_on(dag)))
  cells <- data.frame(.weight = 1)
  for (i in seq_along(order)) {
    name <- order[i]
    chance <- chance_of(dag, name, cells, numbers, nrow(cells))
    yes <- no <- cells
    yes$.weight <- cells$.weight * chance
    no$.weight <- cells$.weight * (1 - chance)
    yes[[name]] <- rep(TRUE, nrow(cells))
    no[[name]] <- rep(FALSE, nrow(cells))
    cells <- if (!name %in% selected_on(dag)) rbind(yes, no) else if (wanted(dag, name)) yes else no

    later <- order[-seq_len(i)]
    needed <- c(result, dag$edges$from[dag$edges$to %in% later])
    kept <- intersect(names(cells), needed)
    if (length(kept) < ncol(cells) - 1) {
      key <- as.integer(as.matrix(cells[kept]) %*% 2^(seq_along(kept) - 1))
      weight <- rowsum(cells$.weight, key)
      cells <- cells[match(rownames(weight), key), c(".weight", kept), drop = FALSE]
      cells$.weight <- weight[, 1]
    }
  }
  cells
}

# Apply `ror` to the two-by-two tables of each stratum: an array, with one layer for each
# combination of the variables to adjust for
by_stratum <- function(dag, cells, ror) {
  strata <- stratified_by(dag, "stratify")
  layers <- stratified_by(dag, "adjust")
  records <- paste0(c(dag$drug, dag$event), "*")
  has_analysis <- "Analysis" %in% names(analyses(dag))

  combinations <- function(names) expand.grid(stats::setNames(rep(list(c(TRUE, FALSE)), length(names)), names))
  matching <- function(names, values) {
    Reduce(`&`, lapply(names, function(name) cells[[name]] == values[[name]]), rep(TRUE, nrow(cells)))
  }
  rows <- function(names) {
    all <- combinations(names)
    if (length(names)) split(all, seq_len(nrow(all))) else list(list())
  }
  results <- lapply(rows(strata), function(stratum) {
    tables <- lapply(rows(layers), function(layer) {
      here <- matching(strata, stratum) & matching(layers, layer)
      total <- function(drug, event) {
        sum(cells$.weight[here & cells[[records[1]]] == drug & cells[[records[2]]] == event])
      }
      c(total(TRUE, TRUE), total(FALSE, TRUE), total(TRUE, FALSE), total(FALSE, FALSE))
    })
    ror(array(unlist(tables), c(2, 2, length(tables))))
  })
  names(results) <- vapply(rows(strata), function(stratum) {
    label <- paste(ifelse(unlist(stratum), "with", "without"), strata, collapse = ", ")
    if (length(strata)) paste("Analysis,", label) else if (has_analysis) "Analysis" else "All reports"
  }, character(1))
  results
}

# Mantel-Haenszel, which is the odds ratio itself if there is only one layer
exact_ror <- function(x) {
  total <- apply(x, 3, sum)
  used <- total > 0
  sum((x[1, 1, ] * x[2, 2, ] / total)[used]) / sum((x[1, 2, ] * x[2, 1, ] / total)[used])
}

ror_with_interval <- function(x) {
  cases <- sum(x[1, 1, ])
  if (dim(x)[3] == 1) {
    result <- pvda::ror(a = x[1, 1, 1], b = x[1, 2, 1], c = x[2, 1, 1], d = x[2, 2, 1])
    return(data.frame(cases, ror = result$ror, lower = result$ror2.5, upper = result$ror97.5))
  }
  # A layer with one report or none says nothing about the odds ratio
  result <- stats::mantelhaen.test(x[, , apply(x, 3, sum) > 1, drop = FALSE])
  data.frame(
    cases, ror = unname(result$estimate), lower = result$conf.int[1], upper = result$conf.int[2]
  )
}
