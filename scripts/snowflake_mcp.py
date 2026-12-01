#!/usr/bin/env python3
"""Servidor MCP (Stdio JSON-RPC 2.0) de solo lectura para Snowflake - Café Andino.

Expone herramientas para ejecutar únicamente consultas SELECT directamente en
Snowflake sin dependencias externas adicionales.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

# Asegurar importación de snowflake_select desde el mismo directorio
SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from snowflake_select import (  # noqa: E402
    DEFAULT_ROW_LIMIT,
    format_markdown_table,
    run_query,
)

SERVER_INFO = {
    "name": "cafe-andino-snowflake-select",
    "version": "1.0.0",
}

TOOLS = [
    {
        "name": "consultar_snowflake",
        "description": (
            "Ejecuta una consulta SQL de solo lectura (únicamente SELECT o WITH ... SELECT) "
            "directamente en Snowflake sobre la base de datos CAFE_ANDINO y devuelve los "
            "resultados reales. Rechaza cualquier operación de escritura, DDL o administración."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "sql": {
                    "type": "string",
                    "description": "Sentencia SQL SELECT única a ejecutar en Snowflake.",
                },
                "role": {
                    "type": "string",
                    "description": (
                        "Rol opcional de Snowflake (ej. ACCOUNTADMIN, R_INGENIERIA, "
                        "R_ANALISIS, R_GERENCIA). Por defecto usa ACCOUNTADMIN."
                    ),
                },
                "schema": {
                    "type": "string",
                    "description": "Esquema por defecto (ANALYTICS, STAGING o RAW).",
                },
                "limit": {
                    "type": "integer",
                    "description": f"Límite máximo de filas (1-1000, defecto {DEFAULT_ROW_LIMIT}).",
                },
            },
            "required": ["sql"],
        },
    },
    {
        "name": "listar_tablas_snowflake",
        "description": (
            "Lista las tablas, vistas y columnas disponibles en CAFE_ANDINO "
            "(esquemas RAW, STAGING y ANALYTICS) mediante SELECT sobre INFORMATION_SCHEMA."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "schema": {
                    "type": "string",
                    "description": "Esquema opcional a filtrar: RAW, STAGING o ANALYTICS.",
                }
            },
        },
    },
]


def _handle_tool_call(name: str, arguments: dict[str, Any]) -> dict[str, Any]:
    try:
        if name == "consultar_snowflake":
            sql = str(arguments.get("sql", ""))
            role = arguments.get("role")
            schema = arguments.get("schema")
            limit = int(arguments.get("limit") or DEFAULT_ROW_LIMIT)
            result = run_query(sql=sql, role=role, schema=schema, max_rows=limit)
            md = format_markdown_table(result)
            payload_text = f"{md}\n\n```json\n{json.dumps(result, ensure_ascii=False)}\n```"
            return {
                "content": [{"type": "text", "text": payload_text}],
                "isError": False,
            }

        if name == "listar_tablas_snowflake":
            schema_filter = (arguments.get("schema") or "").strip().upper()
            if schema_filter and schema_filter not in ("RAW", "STAGING", "ANALYTICS"):
                raise ValueError("El esquema debe ser RAW, STAGING o ANALYTICS.")
            where_clause = (
                f"TABLE_SCHEMA = '{schema_filter}'"
                if schema_filter
                else "TABLE_SCHEMA IN ('RAW', 'STAGING', 'ANALYTICS')"
            )
            sql = (
                "SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, DATA_TYPE "
                "FROM CAFE_ANDINO.INFORMATION_SCHEMA.COLUMNS "
                f"WHERE {where_clause} "
                "ORDER BY TABLE_SCHEMA, TABLE_NAME, ORDINAL_POSITION"
            )
            result = run_query(sql=sql, max_rows=500)
            md = format_markdown_table(result)
            return {
                "content": [{"type": "text", "text": md}],
                "isError": False,
            }

        return {
            "content": [{"type": "text", "text": f"Herramienta desconocida: {name}"}],
            "isError": True,
        }
    except Exception as exc:
        return {
            "content": [{"type": "text", "text": f"ERROR al consultar Snowflake: {exc}"}],
            "isError": True,
        }


def _send_response(msg_id: Any, result: dict[str, Any] | None = None, error: dict[str, Any] | None = None) -> None:
    response: dict[str, Any] = {"jsonrpc": "2.0", "id": msg_id}
    if error is not None:
        response["error"] = error
    else:
        response["result"] = result or {}
    sys.stdout.write(json.dumps(response, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def main() -> int:
    for raw_line in sys.stdin:
        line = raw_line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except json.JSONDecodeError as exc:
            _send_response(None, error={"code": -32700, "message": f"JSON inválido: {exc}"})
            continue

        msg_id = req.get("id")
        method = req.get("method", "")
        params = req.get("params") or {}

        # Notificaciones (sin id) no llevan respuesta
        if msg_id is None:
            continue

        if method == "initialize":
            client_version = params.get("protocolVersion", "2024-11-05")
            _send_response(
                msg_id,
                result={
                    "protocolVersion": client_version,
                    "capabilities": {"tools": {}},
                    "serverInfo": SERVER_INFO,
                },
            )
        elif method == "ping":
            _send_response(msg_id, result={})
        elif method == "tools/list":
            _send_response(msg_id, result={"tools": TOOLS})
        elif method == "tools/call":
            tool_name = params.get("name", "")
            tool_args = params.get("arguments") or {}
            _send_response(msg_id, result=_handle_tool_call(tool_name, tool_args))
        else:
            _send_response(
                msg_id,
                error={"code": -32601, "message": f"Método no soportado: {method}"},
            )
    return 0


if __name__ == "__main__":
    sys.exit(main())
