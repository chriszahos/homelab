"""labstatus: tiny helpdesk ticket logger for the homelab (Flask + PostgreSQL)."""
import os
import socket

import psycopg
from flask import Flask, redirect, render_template_string, request

app = Flask(__name__)
VERSION = os.environ.get("APP_VERSION", "dev")
PER_PAGE = 20

PAGE = """<html lang="en">
<head><meta charset="utf-8"><title>Lab status</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
body { margin: 0; padding: 2em 1em; font-family: "Segoe UI", sans-serif;
  color: #eafff0; background: #000000; }
canvas { position: fixed; inset: 0; z-index: -1; }
main { max-width: 46em; margin: 0 auto; padding: 1.5em 2em; border-radius: 10px;
  background: #000a04; border: 1px solid #1f8f4a; }
h1 { margin-top: 0; color: #4dff88; }
a { color: #4dff88; }
input, button { font: inherit; padding: 0.4em 0.7em; border-radius: 6px; border: 1px solid #1f8f4a; }
input { width: 18em; max-width: 100%; box-sizing: border-box; background: #00180a; color: inherit; }
input::placeholder { color: #9fd6b3; opacity: 1; }
button { background: #4dff88; color: #00210d; cursor: pointer; }
ul { list-style: none; padding: 0; }
li { padding: 0.45em 0; border-bottom: 1px solid #14432a; }
</style></head>
<body>
<canvas id="rain" aria-hidden="true"></canvas>
<main>
<h1>Lab status</h1>
<p>Container: {{ host }} | Version: {{ version }} | Database: {{ db }}</p>
{% if db == "ok" %}
<form method="post" action="/tickets">
  <input name="summary" maxlength="200" required placeholder="New ticket summary" aria-label="New ticket summary">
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
</main>
<script>
const canvas = document.getElementById("rain");
const ctx = canvas.getContext("2d");
const size = 18;
let drops = [];
function resize() {
  canvas.width = window.innerWidth;
  canvas.height = window.innerHeight;
  const rows = canvas.height / size;
  drops = Array.from(Array(Math.ceil(canvas.width / size)), () => Math.floor(Math.random() * rows));
  for (let i = 0; i < 60; i++) draw();
}
function draw() {
  ctx.fillStyle = "rgba(0, 0, 0, 0.07)";
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.fillStyle = "#19c25a";
  ctx.font = size + "px monospace";
  drops.forEach((row, col) => {
    const letter = String.fromCharCode(0x30A0 + Math.floor(Math.random() * 90));
    ctx.fillText(letter, col * size, row * size);
    drops[col] = row * size > canvas.height && Math.random() > 0.96 ? 0 : row + 1;
  });
}
resize();
window.addEventListener("resize", resize);
if (!window.matchMedia("(prefers-reduced-motion: reduce)").matches) setInterval(draw, 70);
</script>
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
