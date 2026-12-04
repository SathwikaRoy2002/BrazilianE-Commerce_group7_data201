# gunicorn settings for Render: listen on Render's port, give slow cloud queries time to finish
import os

bind = f"0.0.0.0:{os.getenv('PORT', '10000')}"
workers = 1      # one worker so every visitor shares the same query cache
threads = 8
timeout = 300
