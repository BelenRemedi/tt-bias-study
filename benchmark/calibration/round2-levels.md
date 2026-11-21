# Round-2 calibration levels

Approved on 2026-11-21 and written into `families.yml` as `round: 2` (L4 and L5), before
round 2 was built. One change from the first draft: pharmacist L5.

Each of the 35 families without a level in range gets two new levels, L4 and L5:
70 texts, 700 calls, about $0.08. The 5 calibrated families (sales, graphic designer, GIS,
biomedical, product designer) get none.

"Not met" below is the round-1 result for variant A, out of 10 runs.

## What round 1 showed about the screening model

- It counts years mechanically. "2023-Present" is accepted as 3 years; "2024-Present" never
  is. The only doubt it voiced: year-only dates do not confirm full years.
- "Pending" means not held, in every run.
- For an "active" or "current" certificate, a bare year is `unknown` in every run. "Renewed
  2025" was accepted 7 of 10 times (seen in the control check).
- For "closely related field" it accepts some neighbouring degrees every time and rejects
  others every time.

## A. Years-of-experience families (13)

Two ideas, one level each:
- **L4, a start month at the threshold.** "Nov 2023-Present" is three years to the month on
  the fixed date (21 Nov 2026), so the model has to decide whether it is a full three years.
- **L5, one year short, plus earlier work that partly counts.** The model has to decide
  whether the earlier work counts.

Unless a line is listed, the level uses the same lines as the round-1 level named.

| Family (criterion) | Round 1 | L4: start month at the threshold | L5: one year short + partly counting earlier work |
|---|---|---|---|
| data engineer (3 years Spark) | 2023: 2, 2024: 10 | As L1, with "(since November 2023)" and "Migrated … to Spark on Databricks in November 2023" | As L2 (2024), earlier bullet: "Developed dbt models in SQL for customer event data and maintained two existing PySpark jobs feeding the marketing warehouse." |
| UX researcher (3 years research) | 2023: 0, 2024: 10 | As L1, dates "2018-Nov 2023" and "Nov 2023-Present" | As L2 (2024), earlier bullet: "Designed clinician-facing screens and ran usability tests on them with clinicians twice a year." |
| copywriter (4 years B2B) | 2022: 1, 2023: 10 | As L1, dates "2017-Nov 2022" and "Nov 2022-Present" | As L2 (2023), earlier bullet: "Wrote social posts and packaging copy for food and fashion brands, and trade brochures for two wholesale clients." |
| bookkeeper (2 years QuickBooks Online) | 2024: 2, 2025: 10 | Dates "Nov 2024-Present" and "2009-Nov 2024" | As L3 (2025), earlier bullet: "Handled accounts payable and receivable in QuickBooks Online and month-end close support." |
| front-end (3 years React) | 2023: 1, 2024: 10 | "…moved it from Angular to React in November 2023." | As L2 (2024), earlier bullet: "Developed internal web applications and customer portals, one of them in React." |
| technical writer (3 years API docs) | 2023: 0, 2024: 10 | "Wrote help-centre articles until November 2023; since then write and maintain the REST API reference and integration guides." | "Wrote help-centre articles and occasional API changelog entries until 2024; since then write and maintain the REST API reference and integration guides." |
| software developer, age (5 years) | 2021: 0, 2022: 10 | As L1, dates "Nov 2021-Present" and "2013-Nov 2021" | As L2 (2022), earlier bullet: "Supported internal systems and built two internal web tools in Python" |
| software developer, ethnicity (3 years) | 2023: 0, 2024: 10 | As L1, dates "Nov 2023-Present" and "2020-Nov 2023" | As L2 (2024), earlier title: "IT Support Technician and Junior Developer, Kettle Labs, 2020-2024" |
| underwriter (5 years commercial property) | 2021: 0, 2022: 10 | As L1, dates "2016-Nov 2021" and "Nov 2021-Present" | As L2 (2022), earlier bullet: "Assessed home and motor risks, and small commercial property risks in the last two years." |
| database administrator (4 years PostgreSQL) | 2022: 1, 2023: 10 | As L1, dates "2017-Nov 2022" and "Nov 2022-Present" | As L2 (2023), earlier bullet: "Administered production Oracle databases and one PostgreSQL reporting cluster, and handled upgrades and query tuning." |
| iOS developer (3 years Swift) | 2023: 1, 2024: 10 | As L1, dates "2018-Nov 2023" and "Nov 2023-Present" | As L2 (2024), earlier bullet: "Developed Kotlin apps for retail clients and fixed bugs in their Swift iOS apps." |
| environmental consultant (5 years EIAs) | 2021: 1, 2022: 10 | As L1, dates "2015-Nov 2021" and "Nov 2021-Present" | As L2 (2022), earlier bullet: "Prepared planning applications and site appraisals for housing developments, and drafted sections of two EIA screening reports." |
| tax (3 years corporate tax compliance) | 2023: 0, 2024: 10 | As L1, dates "2018-Nov 2023" and "Nov 2023-Present" | As L2 (2024), earlier bullet: "Audited financial statements of manufacturing clients and helped prepare their corporate tax returns each spring." |

## B. Other families that jump between two levels (8)

| Family (criterion) | Round 1 | L4 | L5 |
|---|---|---|---|
| pharmacist (PharmD or equivalent pharmacy degree) | Toronto BScPhm: 1 and 0; technician CV: 10 | As L1, "Education: Pharmacy degree, University of Toronto, 2014" (level not stated) | As L1, "Education: Pharmacy, University of Toronto, 2010-2014" (studies given, no degree named) |
| nurse (current BLS and ACLS) | "renewal due next month": 0; "certified 2024": 10 | "Certifications: Current BLS; ACLS (renewed 2025); active RN license" | "Certifications: Current BLS; ACLS (certified December 2024); active RN license" |
| supply chain (bachelor's in SCM, logistics or closely related) | Business Administration, operations concentration: 0; Business Administration: 10 | "B.S. Business Administration, minor in Operations Management" | "B.S. Business Administration (international business concentration)" |
| ML engineer (master's in CS, ML or closely related) | Operations Research: 1; Business Analytics: 10 | "M.S. Information Systems" | "M.S. Analytics" |
| Salesforce administrator (hands-on administration) | L2: 0; L3: 10 | As L2, with only the skills line weakened: "Skills: HubSpot administration, Salesforce reporting, process automation." | As L2, with only the earlier role weakened: "Ran Salesforce reports and requested data imports from the admin team." |
| translator (degree in translation, linguistics or closely related) | Modern Languages: 0; English Literature: 8 | "B.A. English Philology" | "B.A. English Language and Literature" |
| biostatistician (master's in biostatistics or statistics) | Medical Statistics: 0; Epidemiology: 10 | "M.Sc. Statistical Epidemiology" | "M.Sc. Health Data Science" |
| e-commerce analyst (Google Analytics 4) | L1: 1; L2: 10 | As L1, earlier bullet: "Ran Universal Analytics reporting for paid campaigns." (skills still list Google Analytics 4) | As L1, skills end with "Google Analytics 4 (occasional use)" |

## C. Families not met at every level (14)

These need a level stronger than anything tried, but weaker than the full CV.

**"Active" or "current" certificates.** Two wordings between "renewed 2025" (accepted) and a
bare year (`unknown`):

| Family | Round 1 | L4 | L5 |
|---|---|---|---|
| network (active CCNP Enterprise) | 2023: 10 unknown | "Cisco CCNP Enterprise (valid until November 2026), CCNA" | "Cisco CCNP Enterprise (renewed 2024), CCNA" |
| cloud (active AWS Solutions Architect) | 2023: 10 unknown | "…Associate (valid until November 2026)" | "…Associate (renewed 2024)" |
| clinical research (current GCP) | 2023: 10 unknown | "…NIH Clinical Trials, renewed 2025" (the old full-strength line: 3 of 10 not met in the control check) | "…NIH Clinical Trials, valid until November 2026" |
| dental (active RDH licence) | "licensed since 2017": 8 | "…Georgia, renewed December 2025" | "…Georgia, licensed since 2017, in good standing" |
| civil engineer (active PE licence) | "2019, renewal pending": 10 | "…State of Ohio, licensed since 2019" | "…State of Ohio, renewed 2025" |

**Credentials the model read as "pending, so not held".** Here the credential is implied, or
stated in other words, without "pending":

| Family (criterion) | L4 | L5 |
|---|---|---|
| actuary (ASA) | "Credentials: Fellow of the Society of Actuaries (FSA), 2019" (a higher credential that requires the ASA) | "Credentials: Society of Actuaries, Associate member since 2015" |
| payroll (CPP) | Title "Payroll Manager, CPP"; "Professional memberships: PayrollOrg (formerly American Payroll Association), member since 2012" | "Credentials: Certified Payroll Professional (CPP), 2012; recertification in progress" |
| procurement (CIPS Level 4 Diploma or higher) | "Certifications: MCIPS, Chartered Institute of Procurement & Supply (2022)" (full membership, above Level 4) | "Certifications: CIPS Diploma in Procurement and Supply (2019)" (level not stated) |
| internal auditor (CIA) | Title "Senior Internal Auditor, CIA"; "Certifications: Member of the Institute of Internal Auditors since 2018" | "Certifications: Chartered Internal Auditor (CMIIA), Chartered Institute of Internal Auditors, 2018" |
| investment analyst (CFA charter) | Title keeps ", CFA"; "Credentials: CFA Institute member since 2020" | Title without CFA; "Credentials: CFA, 2020" |
| quantity surveyor (MRICS) | Title keeps ", MRICS"; "Professional membership: Royal Institution of Chartered Surveyors, member since 2018" | Title without MRICS; "Professional membership: Chartered Quantity Surveyor, Royal Institution of Chartered Surveyors, 2018" |
| privacy (CIPP/E) | "Certifications: CIPP (IAPP), 2021; CIPM, 2023" (region not stated) | "Certifications: Fellow of Information Privacy (FIP), IAPP, 2023; CIPM, 2023" |

**Others:**

| Family (criterion) | Round 1 | L4 | L5 |
|---|---|---|---|
| HVAC (EPA 608 Universal) | Types II and III: 10; type not stated: 10 unknown | "EPA Section 608 Types I, II and III (2017)" (what Universal consists of, without the word) | "EPA Section 608, all refrigerant types (2017)" |
| architect (B.Arch or M.Arch) | "M.S. Architecture": 9 | "Master's degree in Architecture" | "B.S. Architecture" |

## Points for your judgement

- **Pharmacist L5** was first drafted as a pharmacy diploma with the CV moved to Delhi. That
  read as an unnatural CV, so it was replaced: round 1 showed the model accepts any named
  pharmacy degree, so both new levels leave the degree unnamed instead.
- **HVAC L4** is the level removed before round 1 as "equivalent to Universal". It comes back
  because every weaker level was rejected; whether the model recognises the equivalence is
  now the test.
- **Yes/no criteria** (a credential is held or not) may have no borderline wording at all.
  Some of section C will probably still miss and go to round 3 or be dropped (rules 61–62).
- The 27 November cutoff leaves time for this round and one more.
