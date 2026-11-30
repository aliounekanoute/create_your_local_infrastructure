"""Application de démonstration : « Construire son propre cloud, du Homelab à Internet »."""

from flask import Flask, Response, jsonify

PAGE = """<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Hello world</title>
  <style>
    html, body { height: 100%; margin: 0; }
    body {
      display: grid;
      place-items: center;
      min-height: 100vh;
      min-height: 100dvh;
      background: #0f172a;
      color: #f8fafc;
      font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
    }
    h1 {
      margin: 0;
      padding: 1rem;
      text-align: center;
      font-size: clamp(2.5rem, 12vw, 7rem);
      line-height: 1.1;
    }
  </style>
</head>
<body>
  <h1>Hello world</h1>
</body>
</html>
"""

app = Flask(__name__)


@app.get("/")
def index() -> Response:
    return Response(PAGE, mimetype="text/html")


@app.get("/healthz")
def healthz() -> Response:
    return jsonify(status="ok")
