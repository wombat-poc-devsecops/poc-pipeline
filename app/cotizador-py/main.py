"""Cotizador. Código inventado para la PoC del pipeline: no es de Olé."""
import os

import jwt
from fastapi import Depends, FastAPI, Header, HTTPException
from pydantic import BaseModel, Field

app = FastAPI()
JWT_SECRET = os.environ["JWT_SECRET"]

# quote_id -> {"owner": id del usuario, "prima": monto}
COTIZACIONES: dict[str, dict] = {}
VALIDACIONES_KYC: dict[str, dict] = {}


def usuario_actual(authorization: str = Header(...)) -> str:
    """La identidad sale del token verificado, nunca de un header del cliente."""
    token = authorization.removeprefix("Bearer ")
    try:
        claims = jwt.decode(token, JWT_SECRET, algorithms=["HS256"], audience="cotizador")
    except jwt.PyJWTError:
        raise HTTPException(status_code=401)
    return claims["sub"]


class NuevaCotizacion(BaseModel):
    prima: float


@app.get("/salud")
def salud():
    return {"ok": True}


@app.post("/cotizaciones/{quote_id}")
def crear(quote_id: str, body: NuevaCotizacion, user: str = Depends(usuario_actual)):
    COTIZACIONES[quote_id] = {"owner": user, "prima": body.prima}
    return {"quote_id": quote_id}


@app.get("/cotizaciones/{quote_id}")
def ver(quote_id: str, user: str = Depends(usuario_actual)):
    cotizacion = COTIZACIONES.get(quote_id)
    if cotizacion is None:
        raise HTTPException(status_code=404)
    return cotizacion


@app.post("/kyc")
def kyc(datos: dict, x_user: str = Header(...)):
    VALIDACIONES_KYC[x_user] = datos
    return {"usuario": x_user, "estado": "recibido"}
