# PVdagger (development version)

* `simulate_reports()` simulates reports from a DAG, `compare_ror()` compares their
  reporting odds ratio with the biases listed, and `explore_bias()` tries many numbers,
  to see how large a bias could be. The numbers are not in the DAG: the defaults are
  invented. See the new guide "Could a bias explain this signal?" on the website.

# PVdagger 2.0.0

PVdagger now works from your assumptions. You build a DAG one assumption at a
time, and the package lists the biases that follow from it, their direction, and
what different analyses could do about them.

## Changes that can affect existing code

* `library(PVdagger)` no longer loads DiagrammeR. Scripts that use its functions
  directly need `library(DiagrammeR)`.

* In `create_dag()`, names with spaces or quotes now work as they are. Remove any
  quotes that you had added inside a name: write `"Bipolar disorder"`, not
  `"'Bipolar disorder'"`.

* `create_dag()` now gives an error when the number of signs in a path is wrong,
  or when `scenario` is unknown.

* `create_dag()` can draw a different graph from the same code, as some drawings
  were wrong. The sign of the drug's arrow in chains of colliders and the `Rd`
  label in event competition bias are corrected. Notoriety is now just before
  the measurements, without arrows to `Rd` and `Re`.

## New features

* `pv_dag()` starts a DAG from a drug and an event, with how they are recorded
  and reported. `plot()` draws it, with an optional legend.

* `bias_paths()` lists the biases in a DAG and their direction, and notes when an
  analysis may not fully remove them.

* Add causal structures with `add_confounder()`, `add_mediator()`,
  `add_collider()`, `add_surrogate()` and `add_composite()`.

* Add how reports are made and recorded with `add_measurement()`,
  `add_reporting_factor()`, `add_notoriety()`, `add_ascertainment()`,
  `add_suspicion()` and `add_misrecorded_indication()`. In `add_notoriety()`,
  attention acts on the drug and the event together, through suspicion and prompted
  reports. The paper and `create_dag()` draw it as a common cause of the two records.
  The advice is the same, to use the reports from before the attention, but the new
  DAG agrees with it better.

* Add biases from the other reports in the database with
  `add_drug_competition()`, `add_event_competition()` and
  `add_background_dilution()`.

* Draw any other structure with `add_variable()` and `add_arrow()`. Arrows can be
  left without a sign.

* Show an analysis with `restrict_to()`, `exclude()`, `stratify_by()` and
  `adjust_for()`, which use what is recorded, or with `condition_on()`.

* Three new guides: "Using PVdagger", "Thinking about bias in disproportionality
  analysis", with real cases, and "Seeing the biases in simulated reports". The
  last two are on the website.

## Other changes

* The repository and the website are now called PVdagger, and there is a new logo.

# PVdagger 1.0.0

* First version, with `create_dag()`.
