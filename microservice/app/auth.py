import os
from datetime import datetime, timedelta, timezone
from typing import Any, Dict

import bcrypt
import jwt
from jwt import InvalidTokenError


DEFAULT_JWT_SECRET = "change-me-in-kubernetes-secret"
DEFAULT_JWT_EXP_MINUTES = 30
DEFAULT_JWT_ISSUER = "kong-user-service-client"


def get_jwt_secret() -> str:
    return os.getenv("JWT_SECRET", DEFAULT_JWT_SECRET)


def get_jwt_issuer() -> str:
    return os.getenv("JWT_ISSUER", DEFAULT_JWT_ISSUER)


def hash_password(password: str) -> str:
    hashed = bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt())
    return hashed.decode("utf-8")


def verify_password(password: str, password_hash: str) -> bool:
    return bcrypt.checkpw(password.encode("utf-8"), password_hash.encode("utf-8"))


def create_token(username: str, expires_minutes: int = DEFAULT_JWT_EXP_MINUTES) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": username,
        "iss": get_jwt_issuer(),
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(minutes=expires_minutes)).timestamp()),
    }
    return jwt.encode(payload, get_jwt_secret(), algorithm="HS256")


def decode_token(token: str) -> Dict[str, Any]:
    return jwt.decode(
        token,
        get_jwt_secret(),
        algorithms=["HS256"],
        options={"require": ["sub", "iat", "exp"]},
    )


def try_decode_token(token: str):
    try:
        return True, decode_token(token), None
    except InvalidTokenError as exc:
        return False, None, str(exc)
