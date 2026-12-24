"""labstatus: tiny helpdesk ticket logger for the homelab (Flask + PostgreSQL)."""
import os
import socket

import psycopg
from flask import Flask, redirect, render_template_string, request

app = Flask(__name__)
VERSION = os.environ.get("APP_VERSION", "dev")
PER_PAGE = 20

PAGE = """<html lang="en">
<head><meta charset="utf-8"><title>Lab status</title></head>
<body style="font-family: sans-serif; max-width: 40em; margin: 2em auto;">
<h1>Lab status</h1>
<p>Container: {{ host }} | Version: {{ version }} | Database: {{ db }}</p>
{% if db == "ok" %}
<form method="post" action="/tickets">
  <input name="summary" maxlength="200" required placeholder="New ticket summary">
  <button type="submit">Log ticket</button>
</form>
<ul>
{% for t in tickets %}<li>#{{ t[0] }} {{ t[1].strftime("%Y-%m-%d %H:%M") }} UTC - {{ t[2] }}</li>
{% else %}<li>No tickets yet</li>{% endfor %}
</ul>
<p>{{ total }} tickets | Page {{ page }} of {{ pages }}
{% if page > 1 %}| <a href="/?page={{ page - 1 }}">Newer</a>{% endif %}
{% if page < pages %}| <a href="/?page={{ page + 1 }}">Older</a>{% endif %}</p>
{% endif %}
</body>
</html>"""


def connect():
    """Return a database connection, or None when no database is configured."""
    host = os.environ.get("DB_HOST")
    if not host:
        return None
    with open(os.environ.get("DB_PASSWORD_FILE", "/run/secrets/db_password")) as f:
        password = f.read().strip()
    conn = psycopg.connect(
        host=host,
        dbname=os.environ.get("DB_NAME", "labstatus"),
        user=os.environ.get("DB_USER", "labstatus"),
        password=password,
        connect_timeout=3,
    )
    conn.execute(
        "CREATE TABLE IF NOT EXISTS tickets ("
        "id SERIAL PRIMARY KEY, created TIMESTAMPTZ DEFAULT now(), "
        "summary VARCHAR(200) NOT NULL)"
    )
    conn.commit()
    return conn


@app.get("/")
def index():
    tickets, db, total, pages = [], "not configured", 0, 1
    page = max(request.args.get("page", 1, type=int), 1)
    try:
        conn = connect()
        if conn:
            with conn:
                total = conn.execute("SELECT count(*) FROM tickets").fetchone()[0]
                pages = max((total + PER_PAGE - 1) // PER_PAGE, 1)
                page = min(page, pages)
                tickets = conn.execute(
                    "SELECT id, created, summary FROM tickets ORDER BY id DESC LIMIT %s OFFSET %s",
                    (PER_PAGE, (page - 1) * PER_PAGE),
                ).fetchall()
            db = "ok"
    except Exception as exc:
        app.logger.error("database error: %s", exc)
        db = "error"
    return render_template_string(
        PAGE, host=socket.gethostname(), version=VERSION, db=db, tickets=tickets,
        total=total, page=page, pages=pages,
    )


@app.post("/tickets")
def add_ticket():
    summary = request.form.get("summary", "").strip()[:200]
    if summary:
        conn = connect()
        if conn:
            with conn:
                conn.execute("INSERT INTO tickets (summary) VALUES (%s)", (summary,))
    return redirect("/", code=303)


@app.get("/health")
def health():
    try:
        conn = connect()
        if conn is None:
            return {"status": "ok", "db": "not configured"}
        with conn:
            conn.execute("SELECT 1")
        return {"status": "ok", "db": "ok"}
    except Exception as exc:
        app.logger.error("health check failed: %s", exc)
        return {"status": "error", "db": "error"}, 503
