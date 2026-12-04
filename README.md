# Olist Brazilian E-Commerce - DATA 201 Group 7

A normalized (3NF) MySQL database for the [Olist Brazilian E-Commerce dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), 30 SQL analysis queries, and an interactive Flask dashboard that queries the database live.

**Team:** Sathwika Roy Tulasi · Aimaan Khan · Drumil Patil · Ellie Le - San José State University, Fall 2026

| | |
|---|---|
| Raw data | 9 CSV files, 1,550,922 rows, 52 columns (Sep 2016 - Oct 2018) |
| Database | MySQL 8, 11 tables in 3NF, 11 foreign keys, 758,133 rows |
| Queries | 30 (8 basic + 22 advanced) across subqueries, CTEs, window functions, views, indexing/EXPLAIN |
| Dashboard | Flask + PyMySQL + Apache ECharts, 8 live charts (2 per member), month and state filters, SQL + table view on every chart, light/dark mode |

## Repository layout

```
data/                       raw Olist CSV files
sql/
  01_load.sql               Sathwika  - staging tables + LOAD DATA for all 9 CSVs
  02_schema.sql             Aimaan    - 11 normalized tables, PKs, FKs, CHECK constraints
  03_Cleaning.sql           Drumil    - staging -> 3NF transform and cleaning
  04_verify.sql             Ellie     - row counts, lossless checks, orphan checks
  05_indexes.sql            Sathwika  - performance indexes + fresh table statistics (idempotent)
  06_views.sql              Aimaan    - the 3 views the dashboard reads (A7, D8, S7)
queries/
  sathwika_queries.sql      S1-S7  delivery & performance (incl. EXPLAIN ANALYZE before/after)
  aimaan_queries.sql        A1-A7  sellers & quality (subqueries, CTEs, window function, view)
  drumil_queries.sql        D1-D8  customers (CTE + running total, view, scalar subqueries)
  ellie_queries.sql         E1-E8  sales trends (subquery, CTE, running total, RANK)
  mid_presentation/         the original mid-presentation query files (kept for history)
results/                    saved output of every query + load/verify logs
scripts/run_queries.py      runs a query file and saves results/<member>_results.md
dashboard/
  app.py, db.py             shared Flask app + MySQL helper
  members/<name>.py         each member's 2 charts and their SQL (parameterized)
  templates/index.html      the page: tabs, filters, charts, light/dark mode
  static/vendor/            offline ECharts + fonts
  deploy/, DEPLOY.md        optional: put the dashboard online for free (TiDB Cloud + Render)
docs/
  olist_er_diagram.drawio.pdf          final ER diagram
  Group7_Olist_Technical_Report.docx   technical report (+ .pdf)
  Group7_Olist_Final_Presentation.pptx final slides (+ .pdf)
  Group7_Olist_MidPresentation.pdf     mid-presentation
  screenshots/                         dashboard screenshots used in the report and slides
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
mysql -u root -p < sql/06_views.sql       # views used by 3 dashboard charts
```

**Windows PowerShell** does not support `<`. Run each line through Command Prompt instead, for example:

```powershell
cmd /c "mysql --local-infile=1 -u root -p < sql\01_load.sql"
```

Takes about 50 seconds. Expected final counts: zip_code 19,177 · customer 99,441 · seller 3,095 · category 73 · product 32,951 · orders 99,441 · shipment 100,010 · order_item 102,425 · payment 103,886 · review 98,410 · order_review 99,224.

**2. Run the analysis queries** (any SQL client, or):

```bash
mysql -u root -p < queries/aimaan_queries.sql          # one member
pip install -r dashboard/requirements.txt
cp dashboard/.env.example dashboard/.env               # put your MySQL password in it
python scripts/run_queries.py --all                    # all 4 files -> results/*_results.md
```

S5 runs the same query with `IGNORE INDEX` and `FORCE INDEX` and shows both plans with `EXPLAIN ANALYZE`, so it works at any time after `sql/05_indexes.sql`.

**3. Start the dashboard:**

```bash
python dashboard/app.py        # then open http://127.0.0.1:5001
```

Tabs: Home (dataset overview) and one tab per member with their 2 charts - Aimaan A6, A7 · Drumil D5, D8 · Ellie E6, E7 · Sathwika S6, S7. The month slider and state picker filter every chart; every chart has a `</> SQL` button (the exact SQL with current filters) and a `Table` button. ECharts and fonts are bundled, so it works without internet.

## Query portfolio

| Member | Basic | Advanced | Techniques |
|---|---|---|---|
| Sathwika Roy Tulasi | S1, S2 | S3-S7 | correlated EXISTS, scalar subquery, **indexing + EXPLAIN ANALYZE**, CTEs + UNION ALL, view `vw_state_delivery` |
| Aimaan Khan | A1, A2 | A3-A7 | CTEs, correlated NOT EXISTS, window AVG() OVER (PARTITION BY), subquery in HAVING, view `vw_seller_scorecard` |
| Drumil Patil | D1, D2 | D3-D8 | multi-join HAVING, derived table, CTE + SUM() OVER (running total), view `vw_customer_summary`, scalar subqueries |
| Ellie Le | E1, E2 | E3-E8 | multi-join HAVING, subquery in HAVING, CTE, SUM() OVER (running total), RANK() OVER (PARTITION BY) |

Queries marked `(mid-presentation)` in each file were presented in October and count toward the 7-per-member total. Each query has its domain question, the SQL, the result and the insight.

## Key findings

- **Late delivery kills ratings:** on-time orders average 4.29★; late orders average 2.27★ with 62.4% 1-2 star reviews (S6).
- **Customers rarely return:** 97.8% shop only once; the 2.2% who return spend about 2× as much (D6).
- **Bad sellers ship late:** late hand-offs rise from 4.8% (4.5★+ sellers) to 38.6% (under 3★) (A7).
- **Black Friday changed the level:** every month from Nov 2017 on beat the R$672.5K average month; the last 7 months alone brought 47.6% of the R$13.45M revenue (E6, E7).
- **Indexes:** the `orders(order_status, purchase_ts)` index answers a delivery query about 10× faster (MacBook: 23 ms → 2.3 ms) (S5).

## Contribution map (who commits what)

| Member | Files to commit |
|---|---|
| Sathwika | `sql/05_indexes.sql`, `queries/sathwika_queries.sql`, `results/sathwika_results.md`, `dashboard/members/sathwika.py` |
| Aimaan | `queries/aimaan_queries.sql`, `results/aimaan_results.md`, `dashboard/members/aimaan.py`, shared dashboard shell (`app.py`, `db.py`, `members/__init__.py`, `templates/`, `static/vendor/`, `deploy/`), `scripts/`, `README.md`, `.gitignore` |
| Drumil | `queries/drumil_queries.sql`, `results/drumil_results.md`, `dashboard/members/drumil.py` |
| Ellie | `queries/ellie_queries.sql`, `results/ellie_results.md`, `dashboard/members/ellie.py`, `results/04_verify_output.txt` |
| Anyone (last) | `docs/` (report, slides, screenshots), `queries/mid_presentation/` move, remaining `results/` logs |

## Data source & license

Olist and A. Sionek, *Brazilian E-Commerce Public Dataset by Olist*, Kaggle, 2018 - CC BY-NC-SA 4.0. Apache ECharts (Apache 2.0) and Inter / JetBrains Mono fonts (SIL OFL) are bundled in `dashboard/static/vendor`.

AI use: the team used Claude (Anthropic) as a coding and writing assistant; all queries were run and checked by the team, and results come from our own MySQL runs.
