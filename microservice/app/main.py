from typing import Optional

from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel

from .auth import create_token, try_decode_token, verify_password
from .db import get_user, init_db, list_users


class LoginRequest(BaseModel):
    username: str
    password: str


app = FastAPI(title="user-service")


@app.on_event("startup")
def startup_event() -> None:
    init_db()


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/login")
def login(payload: LoginRequest):
    user = get_user(payload.username)
    if not user or not verify_password(payload.password, user["password_hash"]):
        raise HTTPException(status_code=401, detail="Invalid credentials")

    token = create_token(user["username"])
    return {
        "access_token": token,
        "token_type": "bearer",
        "expires_in": 1800,
    }


@app.get("/verify")
def verify(authorization: Optional[str] = Header(default=None)):
    if not authorization:
        return {"valid": False, "message": "No token provided"}

    if not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=400, detail="Invalid Authorization header")

    token = authorization.split(" ", 1)[1].strip()
    valid, claims, error = try_decode_token(token)
    if not valid:
        return {"valid": False, "error": error}
    return {"valid": True, "claims": claims}


@app.get("/users")
def users():
    return {"users": list_users()}
