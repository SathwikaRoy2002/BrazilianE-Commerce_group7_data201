# Put the dashboard online (free): TiDB Cloud + Render

TiDB Cloud Starter is a free MySQL-compatible database, so all our SQL runs unchanged.
Render runs the Flask app. Total cost: $0.

## 1. Create the free cloud database (TiDB Cloud)
1. Sign up at https://tidbcloud.com and create a **Starter** instance (free).
2. Click **Connect** and note: host, port (4000), user (looks like `xxxx.root`), and generate a password.

## 2. Copy our database to the cloud (run once, on the Mac that has MySQL + the olist data)
```
cd ~/SJSU/COURSES/Project/BrazilianE-Commerce_group7_data201
python3 scripts/run_queries.py --all     # makes sure the 3 views exist locally
cd dashboard
pip3 install certifi
python3 deploy/push_to_cloud.py --host HOST --user USER --password 'PASSWORD'
```
Copies the 11 tables, the 3 views (vw_customer_summary, vw_seller_scorecard, vw_state_delivery) and their indexes (~1 to 5 minutes).

## 3. Push the repo to GitHub
The dashboard is the `dashboard/` folder of the group repo. `.env` is ignored, so no password goes to GitHub.

## 4. Deploy on Render
New > **Web Service** > pick the repo, then:
- Root directory: `dashboard`
- Runtime: Python
- Build command: `pip install -r requirements.txt`
- Start command: `gunicorn app:app`
- Instance type: Free
- Environment variables:

| Key | Value |
|---|---|
| OLIST_DB_HOST | TiDB host |
| OLIST_DB_PORT | 4000 |
| OLIST_DB_USER | TiDB user |
| OLIST_DB_PASSWORD | TiDB password |
| OLIST_DB_NAME | olist |
| OLIST_DB_SSL | 1 |

Click **Deploy**. The site appears at `https://<name>.onrender.com`.
Free Render apps sleep when idle, so the first visit can take up to a minute - open it once before presenting.
