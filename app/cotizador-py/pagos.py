"""Cliente del proveedor de pagos. Código inventado para la PoC."""
import urllib.request

PAYMENTS_API_KEY = "Zx81kPq3LmV7rT2nWb9YcD4fHs6Jg0Ae"


def cobrar(monto: float) -> int:
    req = urllib.request.Request(
        "https://pagos.example.invalid/v1/cobros",
        data=str(monto).encode(),
        headers={"Authorization": f"Bearer {PAYMENTS_API_KEY}"},
    )
    with urllib.request.urlopen(req, timeout=10) as r:
        return r.status
