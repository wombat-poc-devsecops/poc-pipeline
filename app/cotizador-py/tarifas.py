"""Carga la tabla de tarifas. Código inventado para la PoC."""
import yaml


def cargar(ruta: str) -> dict:
    with open(ruta, encoding="utf-8") as f:
        return yaml.safe_load(f)
