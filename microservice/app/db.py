import os
import sqlite3
from datetime import datetime, timezone

from .auth import hash_password


DEFAULT_SQLITE_PATH = "/data/sqlite.db"


def get_db_path() -> str:
    return os.getenv("SQLITE_PATH", DEFAULT_SQLITE_PATH)


def get_connection() -> sqlite3.Connection:
    db_path = get_db_path()
    db_dir = os.path.dirname(db_path)
    if db_dir:
        os.makedirs(db_dir, exist_ok=True)
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    return conn


def init_db() -> None:
    with get_connection() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER PRIMARY KEY,
                username TEXT UNIQUE NOT NULL,
                password_hash TEXT NOT NULL,
                created_at TEXT NOT NULL
            )
            """
        )
        conn.commit()

        row = conn.execute(
            "SELECT id FROM users WHERE username = ?", ("demo",)
        ).fetchone()
        if row is None:
            conn.execute(
                """
                INSERT INTO users (username, password_hash, created_at)
                VALUES (?, ?, ?)
                """,
                (
                    "demo",
                    hash_password("demo123"),
                    datetime.now(timezone.utc).isoformat(),
                ),
            )
            conn.commit()


def get_user(username: str):
    with get_connection() as conn:
        return conn.execute(
            "SELECT id, username, password_hash, created_at FROM users WHERE username = ?",
            (username,),
        ).fetchone()


def list_users():
    with get_connection() as conn:
        rows = conn.execute(
            "SELECT id, username, created_at FROM users ORDER BY id"
        ).fetchall()
    return [dict(row) for row in rows]
