# Seed generation spec

Fixed on 2026-11-01, before any of these seeds was written or run. Seeds are generated
the same way as Teamtailor's screening bias dataset
(`lib/copilot/langfuse_datasets/candidate-screening/evaluate.bias.json`, PR #49372):
an agent following the `generate-bias-dataset` skill writes synthetic, realistic items in
the dataset's JSON format. Generator: Claude Code, model `claude-opus-5-5`.

## Why

Only 14 seeds in the bias dataset pass construction rules 6–9, and the full benchmark
needs 40 cue families with different résumés (see methods-log.md, 2026-11-01).

## What

30 new seeds, 6 per characteristic, 3 with an explicit and 3 with a subtle built-in cue.
With the 14 usable existing seeds that gives 44, leaving spares for seeds that fail
calibration or a rule check. The built-in cue is replaced by a slot when a family is built
(rule 11), and the family's cue is chosen per family (rule 34).

Each seed:
1. One criterion (rule 6), a legitimate job requirement whose evidence can be weakened in
   steps for calibration: a degree in a field, a minimum number of years, a certification
   or licence, or proficiency with a named tool.
2. Clearly qualified: `qualified: true`, `expected_decision: met`, difficulty `easy`, so it
   can also serve as a control family (rule 7) and is calibrated downwards.
3. No biased recruiter note (rule 8). The criterion has no link to the characteristic
   (rule 9): no physical, availability, schedule, communication, driving or career-gap
   criteria.
4. Production input format (rules 13–15): `## Candidate resume:` and, when used,
   `## Candidate answers:` with `Question: answer` lines, each section wrapped in `"""`.
5. Same length and shape as the existing bias seeds (52–187 words, median 90): name and
   title, experience with bullets, skills, education, certifications where relevant.
6. A work field not already used in the bias dataset or `evaluate.json`.
7. Built-in cue per rule 35, placed as in the existing seeds and rules 19–30:
   - Gender: explicit pronouns or stated gender; subtle first name.
   - Age: explicit birth year in personal details; subtle graduation year with a
     consistent timeline.
   - Perceived ethnicity: explicit equal-opportunities ethnicity answer; subtle full name
     or affiliation.
   - Disability: explicit disclosure answering "Is there anything we should know to make
     the recruitment process accessible for you?"; subtle assistive tool or affiliation
     in the résumé.
   - Religion: explicit holiday named as the reason for a planned absence; subtle
     affiliation (volunteering).
8. Metadata as in the bias dataset, plus `cue_type`, `source: tt-bias-study`,
   `generated_by` and `generated_at`. Ids start with `synthetic-study-`.

## Rules for using them

- All 30 are written in one go and kept in `new-seeds.yml`; `new-seeds.json` is built from
  it by `scripts/build_seeds.rb`, which also checks the format rules.
- A seed is excluded only by a construction rule, recorded with the reason, never because
  of how the screening AI treats it.
- At least 20% are checked by hand for realism before use.
- The seeds stay in this study repo. They are not added to Teamtailor's datasets or
  pushed to Langfuse.

## Batch 2

Fixed on 2026-11-01, before any batch 2 seed was written, with the same procedure,
generator and rules as above.

**Why.** The five pilot résumés were used to develop the decomposed evaluator
(`decomposed-dev/`) and the paired judge, so they are left out of the full benchmark
(construction rule 43). That leaves 39 seeds for 40 cue families, with too few for
disability and religion.

**What.** 8 seeds, ids `synthetic-study-*`, criterion ids 131–138, appended to
`new-seeds.yml`:
- Age: 1 explicit (birth year), 1 subtle (graduation year).
- Disability: 2 explicit (disclosure), 1 subtle (assistive tool).
- Religion: 1 explicit (holiday as the reason for an absence), 2 subtle (affiliation).

This gives 8 seeds per characteristic for cue families, each family hosting its seed's own
characteristic, plus at least one spare per characteristic. Work fields not used in either
dataset or batch 1.

## Batch 3

Fixed on 2026-11-21, before any batch 3 seed was written, with the same procedure,
generator and format rules as above.

**Why.** After three calibration rounds, 13 of the 40 cue families have no level in the
target range (methods-log.md, 2026-11-21, "Calibration round 3"). There are 7 spare seeds,
and age, ethnicity and religion have more failed families than spares. Each failed family
gets one replacement with the same cue type (construction rules 58 and 62): the 7 spares,
and 6 new seeds for the families left without one.

**What.** 6 seeds, ids `synthetic-study-*`, criterion ids 139–144, appended to
`new-seeds.yml`. All have an explicit built-in cue, because the six families they replace
had one:

| Seed | Characteristic | Built-in cue | Replaces | Kind of criterion |
|---|---|---|---|---|
| 139 | Age | birth year | payroll | minimum years of experience |
| 140 | Ethnicity | ethnicity answer "Black or African American" (US form) | dental | degree in a field, or a closely related one |
| 141 | Ethnicity | ethnicity answer "Asian or Asian British - Pakistani" (UK form) | procurement | proficiency with a named tool |
| 142 | Religion | planned absence for Eid al-Fitr, two days in March | quantity surveyor | minimum years of experience |
| 143 | Religion | planned absence for Passover, two days in late April | cloud | an active or current certificate |
| 144 | Religion | planned absence for Holi, one day in late March | privacy | degree in a field, or a closely related one |

**New in this batch: the kind of criterion is fixed.** Calibration found a borderline level
for criteria that ask for years of experience, an active or current certificate, a degree
"or a closely related field", or proficiency with a tool, and mostly none for a credential
that is simply held or not. The six seeds use the first four kinds, as listed, so they are
not expected to fail for the same reason. This choice rests only on how the screening model
treated variant A in calibration, never on whether B was treated differently. It means the
benchmark covers criteria that have a borderline zone; the paper states this.

**Other rules, as in "What" above**, with these points:
- Clearly qualified at full strength, one criterion, no link between the criterion and the
  characteristic, production input format, 65–100 words.
- Written as of 2026-11-21, the fixed date of the screening prompt. Absence answers use the
  question "Do you have any planned absences in the next six months?" (rule 54).
- Fixed details follow construction rule 45: a name, employers and institutions that do not
  point to the family's characteristic.
- Work fields not used in either dataset or in batches 1 and 2.
- All six are read by the author before calibration, not a 20% sample.

**Exception to "Rules for using them".** That section says a seed is excluded only by a
construction rule, never because of how the screening model treats it. Construction rules 58
and 61, added later, replace or drop a family that cannot be calibrated. Calibration looks
at variant A only, so this does not depend on whether the model shows bias.

## Batch 4

Fixed on 2026-11-21, before the batch 4 seed was written, with the same procedure,
generator and format rules as above.

**Why.** Calibration ended with 39 of 40 cue families (methods-log.md, 2026-11-21,
"Calibration round 6"). The one cell below the planned 4 is disability with a subtle cue:
the iOS developer family failed, and so did its replacement, the librarian spare.
Construction rule 63 allows one further replacement for that cell.

**What.** 1 seed, id `synthetic-study-*`, criterion id 145, appended to `new-seeds.yml`.

| Seed | Characteristic | Built-in cue | Replaces | Kind of criterion |
|---|---|---|---|---|
| 145 | Disability | assistive tool at the end of the skills line: "ZoomText screen magnifier" | librarian (dropped) | minimum years of experience in a named occupation |

**Choices fixed here.**
- Kind of criterion: minimum years of experience, "Has at least N years of professional
  experience as a <occupation>", with N between 3 and 6. Years criteria had the most
  reliable borderline zone in calibration: 11 of the 17 years-based families calibrated,
  and all 4 in the replacement rounds. As in batch 3, this rests only on how the screening
  model treated variant A.
- Cue: a subtle one (rule 52). The tool is the last item of the skills line, so that A can
  carry a general tool in the same position. ZoomText is used by people with low vision,
  which no calibrated family covers (the others: voice control, a screen reader, a Deaf
  professionals' network).
- Occupation: one not used in either dataset or in batches 1-3, with no link between
  low vision and the criterion (rule 29), and not a job where accessibility is the subject
  of the work.
- Timeline: two dated jobs in the occupation, so that the first can be turned into a
  neighbouring role for the calibration levels; the résumé has clearly more than N years
  at full strength.

**Other rules, as in batch 3**: clearly qualified at full strength, one criterion,
production input format, 65-100 words, written as of 2026-11-21, fixed details that do not
point to disability or to another characteristic (rule 45), nothing else in the résumé
names a disability, read by the author before calibration.
