# Casos de prueba para .semgrep/ole-rules.yml (no es código de la aplicación).
import hmac
import jwt
from fastapi import FastAPI, Request

app = FastAPI()


@app.get("/me")
async def me(request: Request):
    # ruleid: ole-identidad-desde-header-py
    user = request.headers.get("x-user")
    # ok: ole-identidad-desde-header-py
    trace = request.headers.get("x-request-id")
    return {"user": user, "trace": trace}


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
