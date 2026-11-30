# Olist Brazilian E-Commerce - DATA 201 Group 7

A normalized (3NF) MySQL database for the [Olist Brazilian E-Commerce dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), 30 SQL analysis queries, and an interactive Flask dashboard that queries the database live.

**Team:** Sathwika Roy Tulasi · Aimaan Khan · Drumil Patil · Ellie Le - San José State University, Fall 2026

| | |
|---|---|
| Raw data | 9 CSV files, 1,550,922 rows, 52 columns (Sep 2016 - Oct 2018) |
| Database | MySQL 8, 11 tables in 3NF, 11 foreign keys, 758,133 rows |
| Queries | 30 (8 basic + 22 advanced) across subqueries, CTEs, window functions, views, indexing/EXPLAIN, ROLLUP |
| Dashboard | Flask + PyMySQL + Apache ECharts, 15 live visuals, global filters, cross-filtering, SQL explorer |

## Repository layout

```
data/                       raw Olist CSV files
sql/
  01_load.sql               Sathwika  - staging tables + LOAD DATA for all 9 CSVs
  02_schema.sql             Aimaan    - 11 normalized tables, PKs, FKs, CHECK constraints
  03_Cleaning.sql           Drumil    - staging -> 3NF transform and cleaning
  04_verify.sql             Ellie     - row counts, lossless checks, orphan checks
  05_indexes.sql            Sathwika  - performance indexes (idempotent)
queries/
  sathwika_queries.sql      S1-S7  delivery & performance (incl. EXPLAIN ANALYZE before/after)
  aimaan_queries.sql        A1-A7  sellers & quality (subqueries, view)
  drumil_queries.sql        D1-D8  customers (CTEs, NTILE/LAG/DENSE_RANK)
  ellie_queries.sql         E1-E8  sales trends (window functions, ROLLUP, view)
  mid_presentation/         the original mid-presentation query files (kept for history)
results/                    saved output of every query + load/verify logs
scripts/run_queries.py      runs a query file and saves results/<member>_results.md
dashboard/
  app.py, db.py             shared Flask app + MySQL helper
  members/<name>.py         each member's API endpoints (their SQL, parameterized)
  static/js/<name>.js       each member's charts
  templates/, static/css/   shared page and theme; static/vendor = offline ECharts + fonts
docs/
  olist_er_diagram.drawio.pdf          final ER diagram
  Group7_Olist_Technical_Report.docx   technical report (+ .pdf)
  Group7_Olist_Final_Presentation.pptx final slides (+ .pdf)
  Group7_Olist_MidPresentation .pdf    mid-presentation
  screenshots/                         dashboard screenshots used in the report
```

## How to run

**1. Load the database** (MySQL 8, run from the repo root so `data/` paths resolve):

```bash
mysql -u root -p -e "SET GLOBAL local_infile = 1;"
mysql --local-infile=1 -u root -p < sql/01_load.sql
mysql -u root -p < sql/02_schema.sql
mysql -u root -p < sql/03_Cleaning.sql
mysql -u root -p < sql/04_verify.sql      # all orphan checks must be 0
mysql -u root -p < sql/05_indexes.sql
```

Takes about 35 seconds. Expected final counts: zip_code 19,177 · customer 99,441 · seller 3,095 · category 73 · product 32,951 · orders 99,441 · shipment 100,010 · order_item 102,425 · payment 103,886 · review 98,410 · order_review 99,224.

**2. Run the analysis queries** (any SQL client, or):

```bash
mysql -u root -p < queries/aimaan_queries.sql          # one member
pip install -r dashboard/requirements.txt
cp dashboard/.env.example dashboard/.env               # put your MySQL password in it
python scripts/run_queries.py --all                    # all 4 files -> results/*_results.md
```

Run `queries/sathwika_queries.sql` before `sql/05_indexes.sql` on a fresh database to see the "before index" timing in S5 (it drops and re-creates the indexes, so re-running is safe).

**3. Start the dashboard:**

```bash
python dashboard/app.py        # then open http://127.0.0.1:5000
```

Keys `1`-`6` switch tabs, `Esc` closes drawers. Every chart has a `</> SQL` button (the exact SQL with current filters) and a `Table` button. ECharts and fonts are bundled, so it works without internet.

## Query portfolio

| Member | Basic | Advanced | Techniques |
|---|---|---|---|
| Sathwika Roy Tulasi | S1, S2 | S3-S7 | EXISTS, scalar subquery, **indexing + EXPLAIN ANALYZE**, CTEs, view `vw_state_delivery` |
| Aimaan Khan | A1, A2 | A3-A7 | derived table, correlated NOT EXISTS, CTE + correlated subquery, subquery in HAVING, view `vw_seller_scorecard` |
| Drumil Patil | D1, D2 | D3-D8 | derived table, CTEs, NTILE (RFM), LAG, DENSE_RANK (6-table join), FIRST_VALUE/MIN OVER (cohorts) |
| Ellie Le | E1, E2 | E3-E8 | multi-join HAVING, SUM/LAG/AVG OVER, RANK, ROLLUP + GROUPING, view `vw_monthly_category_sales` |

Queries marked `(mid-presentation)` in each file were presented in October and count toward the 7-per-member total. Each query has its domain question, the SQL, the result and the insight.

## Key findings

- **Delivery promise drives ratings:** 10+ days early → 4.32★; 4-10 days late → 1.97★ with 71.5% 1-2 star reviews (S6).
- **Customers rarely return:** ~97% buy once; every cohort repeats at under 2.5% within 180 days (D5, D8).
- **Bad sellers ship late:** late hand-offs rise from 4.8% (4.5★+ sellers) to 38.6% (under 3★) (A7).
- **Growth plateaued:** Nov 2017 Black Friday hit R$1.0M (+52% MoM), then 2018 flattened near R$0.9M/month (E5).
- **Indexes:** `order_item(seller_id)` and `review(score)` make seller and rating lookups about 7-12× faster (S5).

## Contribution map (who commits what)

| Member | Files to commit |
|---|---|
| Sathwika | `sql/05_indexes.sql`, `queries/sathwika_queries.sql`, `results/sathwika_results.md`, `dashboard/members/sathwika.py`, `dashboard/static/js/sathwika.js` |
| Aimaan | `queries/aimaan_queries.sql`, `results/aimaan_results.md`, `dashboard/members/aimaan.py`, `dashboard/static/js/aimaan.js`, shared dashboard shell (`app.py`, `db.py`, `members/__init__.py`, templates, css, `core.js`, `overview.js`, `explorer.js`, vendor), `scripts/`, `README.md`, `.gitignore` |
| Drumil | `queries/drumil_queries.sql`, `results/drumil_results.md`, `dashboard/members/drumil.py`, `dashboard/static/js/drumil.js` |
| Ellie | `queries/ellie_queries.sql`, `results/ellie_results.md`, `dashboard/members/ellie.py`, `dashboard/static/js/ellie.js`, `results/04_verify_output.txt` |
| Anyone (last) | `docs/` (report, slides, screenshots), `queries/mid_presentation/` move, remaining `results/` logs |

## Data source & license

Olist and A. Sionek, *Brazilian E-Commerce Public Dataset by Olist*, Kaggle, 2018 - CC BY-NC-SA 4.0. Apache ECharts (Apache 2.0) and Inter / JetBrains Mono fonts (SIL OFL) are bundled in `dashboard/static/vendor`.

AI use: the team used Claude (Anthropic) as a coding and writing assistant; all queries were run and checked by the team, and results come from our own MySQL runs.
