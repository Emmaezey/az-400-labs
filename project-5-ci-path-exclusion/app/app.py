"""Tiny Flask app used to prove which commits trigger CI."""
from flask import Flask, jsonify

app = Flask(__name__)
VERSION = "1.0.0"


@app.get("/")
def index():
    return jsonify(service="project5-api", version=VERSION)


@app.get("/health")
def health():
    return jsonify(status="ok")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
