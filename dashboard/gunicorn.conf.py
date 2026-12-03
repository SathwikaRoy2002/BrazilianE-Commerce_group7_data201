# gunicorn settings for Render: listen on Render's port, give slow first queries time to finish
import os

bind = f"0.0.0.0:{os.getenv('PORT', '10000')}"
workers = 2
threads = 4
timeout = 120
