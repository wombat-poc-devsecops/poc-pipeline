# Casos de prueba para .semgrep/ole-rules.yml (no es código de la aplicación).
import hmac
import jwt
from typing import Annotated

from fastapi import FastAPI, Header, Request

app = FastAPI()


@app.get("/me")
async def me(request: Request):
    # ruleid: ole-identidad-desde-header-py
    user = request.headers.get("x-user")
    # ok: ole-identidad-desde-header-py
    trace = request.headers.get("x-request-id")
    return {"user": user, "trace": trace}


@app.post("/kyc")
# ruleid: ole-identidad-desde-header-fastapi
def kyc(datos: dict, x_user: str = Header(...)):
    return {"usuario": x_user}


@app.get("/tenant")
# ruleid: ole-identidad-desde-header-fastapi
async def tenant(x_tenant_id: Annotated[str, Header()]):
    return {"tenant": x_tenant_id}


@app.get("/trace")
# ok: ole-identidad-desde-header-fastapi
def trace(x_request_id: str = Header(...)):
    return {"trace": x_request_id}


# ruleid: ole-webhook-sin-verificacion-de-firma-py
@app.post("/webhooks/provider")
async def provider_webhook(request: Request):
    payload = await request.json()
    return {"ok": True, "payload": payload}


# ok: ole-webhook-sin-verificacion-de-firma-py
@app.post("/webhooks/signed")
async def signed_webhook(request: Request):
    body = await request.body()
    expected = hmac.new(b"secret-from-env", body, "sha256").hexdigest()
    if not hmac.compare_digest(expected, request.headers.get("x-signature", "")):
        return {"ok": False}
    return {"ok": True}


def insecure(token):
    # ruleid: ole-jwt-sin-verificar-py
    return jwt.decode(token, options={"verify_signature": False})


def secure(token, key):
    # ok: ole-jwt-sin-verificar-py
    return jwt.decode(token, key, algorithms=["RS256"], audience="api", issuer="ole")
