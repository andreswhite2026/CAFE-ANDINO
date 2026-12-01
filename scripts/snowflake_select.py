#!/usr/bin/env python3
"""Cliente de solo lectura (SELECT) para Snowflake - Plataforma Café Andino.

Permite validar y ejecutar únicamente consultas SELECT / WITH ... SELECT
directamente contra Snowflake sin requerir dependencias externas fuera de
la librería estándar y `requests` (o `snowflake.connector` si está instalado).
"""

from __future__ import annotations

import argparse
import datetime
import gzip
import json
import os
import re
import sys
import time
import uuid
from pathlib import Path
from typing import Any

import requests

DEFAULT_ROW_LIMIT = 200
MAX_ROW_LIMIT = 1000

FORBIDDEN_KEYWORDS = (
    "INSERT",
    "UPDATE",
    "DELETE",
    "MERGE",
    "UPSERT",
    "DROP",
    "ALTER",
    "CREATE",
    "TRUNCATE",
    "COPY",
    "PUT",
    "REMOVE",
    "GRANT",
    "REVOKE",
    "EXECUTE",
    "CALL",
    "COMMIT",
    "ROLLBACK",
)


def load_env(env_path: Path | None = None) -> None:
    """Carga variables desde .env si no existen ya en el entorno."""
    if env_path is None:
        env_path = Path(__file__).resolve().parent.parent / ".env"
    if not env_path.exists():
        return
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        os.environ.setdefault(key, value)


def _strip_sql_comments_and_strings(sql: str) -> str:
    """Elimina literales de cadena y comentarios SQL para inspección segura."""
    pattern = re.compile(
        r"--[^\n]*"
        r"|/\*[\s\S]*?\*/"
        r"|'(?:''|[^'])*'"
        r'|"(?:""|[^"])*"',
        re.MULTILINE,
    )
    return pattern.sub(" ", sql)


def validate_select_only(sql: str) -> str:
    """Valida que el SQL sea una única sentencia SELECT (o CTE WITH ... SELECT).

    Retorna el SQL normalizado (sin punto y coma final) o lanza ValueError.
    """
    if not sql or not sql.strip():
        raise ValueError("La consulta SQL está vacía.")

    cleaned = sql.strip()
    if cleaned.endswith(";"):
        cleaned = cleaned[:-1].strip()

    sanitized = _strip_sql_comments_and_strings(cleaned)

    # Prohibir múltiples sentencias separadas por ';'
    if ";" in sanitized:
        raise ValueError(
            "Solo se permite ejecutar una única sentencia SELECT a la vez."
        )

    tokens = re.findall(r"[A-Za-z_][A-Za-z0-9_]*", sanitized.upper())
    if not tokens:
        raise ValueError("La consulta SQL no contiene una instrucción válida.")

    first = tokens[0]
    if first not in ("SELECT", "WITH"):
        raise ValueError(
            f"Operación no permitida ('{first}'). Este agente únicamente ejecuta consultas SELECT."
        )

    if first == "WITH" and "SELECT" not in tokens[1:]:
        raise ValueError(
            "Una consulta WITH (CTE) debe terminar en una sentencia SELECT."
        )

    forbidden_found = [tok for tok in tokens if tok in FORBIDDEN_KEYWORDS]
    if forbidden_found:
        raise ValueError(
            f"Palabra clave prohibida detectada ({forbidden_found[0]}). "
            "Este agente es estrictamente de solo lectura (SELECT únicamente)."
        )

    return cleaned


def _format_cell_value(val: Any, col_meta: dict[str, Any]) -> Any:
    """Convierte tipos internos JSON de Snowflake (ej. DATE como días desde epoch)."""
    if val is None:
        return None
    col_type = (col_meta.get("type") or "").lower()
    if col_type == "date":
        try:
            days = int(val)
            return (datetime.date(1970, 1, 1) + datetime.timedelta(days=days)).isoformat()
        except (ValueError, TypeError):
            return val
    if col_type in ("timestamp_ntz", "timestamp_ltz", "timestamp_tz"):
        try:
            ts_str = str(val).split()[0]
            ts_float = float(ts_str)
            dt = datetime.datetime.fromtimestamp(ts_float, tz=datetime.timezone.utc)
            return dt.strftime("%Y-%m-%d %H:%M:%S")
        except (ValueError, TypeError):
            return val
    return val


def _normalize_account(account: str) -> str:
    account = account.strip()
    if account.startswith("https://"):
        account = account[len("https://") :]
    if account.startswith("http://"):
        account = account[len("http://") :]
    account = account.split(".snowflakecomputing.com")[0].split("/")[0]
    return account


class SnowflakeHTTPClient:
    """Cliente HTTPS directo para consultas SQL en Snowflake usando `requests`."""

    def __init__(
        self,
        account: str,
        user: str,
        password: str,
        role: str = "ACCOUNTADMIN",
        warehouse: str = "WH_CONSULTA",
        database: str = "CAFE_ANDINO",
        schema: str = "ANALYTICS",
        timeout: int = 60,
    ) -> None:
        self.account = _normalize_account(account)
        self.base_url = f"https://{self.account}.snowflakecomputing.com"
        self.user = user
        self.password = password
        self.role = role
        self.warehouse = warehouse
        self.database = database
        self.schema = schema
        self.timeout = timeout
        self.token: str | None = None
        self.sequence_id = 0
        self.session = requests.Session()

    def connect(self) -> None:
        params = {
            "warehouse": self.warehouse,
            "databaseName": self.database,
            "schemaName": self.schema,
            "roleName": self.role,
        }
        payload = {
            "data": {
                "CLIENT_APP_ID": "PythonConnector",
                "CLIENT_APP_VERSION": "3.12.0",
                "SVN_REVISION": "0",
                "ACCOUNT_NAME": self.account,
                "LOGIN_NAME": self.user,
                "PASSWORD": self.password,
                "CLIENT_ENVIRONMENT": {
                    "APPLICATION": "CafeAndinoConsultaAgent",
                    "OS": "Linux",
                    "PYTHON_VERSION": "3.12",
                },
                "SESSION_PARAMETERS": {
                    "CLIENT_SESSION_KEEP_ALIVE": False,
                    "PYTHON_CONNECTOR_QUERY_RESULT_FORMAT": "json",
                },
            }
        }
        resp = self.session.post(
            f"{self.base_url}/session/v1/login-request",
            params=params,
            json=payload,
            headers={
                "Content-Type": "application/json",
                "Accept": "application/snowflake",
            },
            timeout=self.timeout,
        )
        resp.raise_for_status()
        body = resp.json()
        if not body.get("success"):
            raise RuntimeError(
                f"Error de autenticación en Snowflake ({body.get('code')}): {body.get('message')}"
            )
        self.token = body["data"]["token"]

    def close(self) -> None:
        if not self.token:
            return
        try:
            self.session.post(
                f"{self.base_url}/session",
                params={"delete": "true"},
                headers={
                    "Authorization": f'Snowflake Token="{self.token}"',
                    "Accept": "application/json",
                },
                timeout=10,
            )
        except Exception:
            pass
        finally:
            self.token = None
            self.session.close()

    def __enter__(self) -> "SnowflakeHTTPClient":
        self.connect()
        return self

    def __exit__(self, exc_type: Any, exc_val: Any, exc_tb: Any) -> None:
        self.close()

    def _download_chunk(self, chunk_info: dict[str, Any]) -> list[list[Any]]:
        url = chunk_info["url"]
        headers = chunk_info.get("headers") or {}
        resp = self.session.get(url, headers=headers, timeout=self.timeout)
        resp.raise_for_status()
        raw = resp.content
        if raw[:2] == b"\x1f\x8b":
            raw = gzip.decompress(raw)
        text = raw.decode("utf-8").strip()
        if not text:
            return []
        # Snowflake chunks suelen venir como JSON array sin corchetes exteriores o JSON completo
        if text.startswith("["):
            return json.loads(text)
        return json.loads(f"[{text.rstrip(',')}]")

    def execute_select(self, sql: str, max_rows: int = DEFAULT_ROW_LIMIT) -> dict[str, Any]:
        validated_sql = validate_select_only(sql)
        if not self.token:
            raise RuntimeError("No hay sesión activa en Snowflake.")

        self.sequence_id += 1
        request_id = str(uuid.uuid4())
        start = time.monotonic()

        resp = self.session.post(
            f"{self.base_url}/queries/v1/query-request",
            params={"requestId": request_id},
            json={
                "sqlText": validated_sql,
                "sequenceId": self.sequence_id,
                "asyncExec": False,
            },
            headers={
                "Content-Type": "application/json",
                "Accept": "application/snowflake",
                "Authorization": f'Snowflake Token="{self.token}"',
            },
            timeout=self.timeout,
        )
        resp.raise_for_status()
        body = resp.json()

        # Polling si la consulta sigue en curso (código 333334 o 333333)
        while body.get("code") in ("333333", "333334"):
            result_url = (body.get("data") or {}).get("getResultUrl")
            if not result_url:
                break
            time.sleep(0.5)
            poll = self.session.get(
                f"{self.base_url}{result_url}",
                headers={
                    "Accept": "application/snowflake",
                    "Authorization": f'Snowflake Token="{self.token}"',
                },
                timeout=self.timeout,
            )
            poll.raise_for_status()
            body = poll.json()

        if not body.get("success"):
            raise RuntimeError(
                f"Error SQL en Snowflake ({body.get('code')}): {body.get('message')}"
            )

        data = body.get("data") or {}
        rowtype = data.get("rowtype") or []
        columns = [col.get("name", f"COL_{i}") for i, col in enumerate(rowtype)]
        rows: list[list[Any]] = list(data.get("rowset") or [])

        for chunk in data.get("chunks") or []:
            if len(rows) >= max_rows:
                break
            rows.extend(self._download_chunk(chunk))

        total_returned = len(rows)
        truncated = total_returned > max_rows
        if truncated:
            rows = rows[:max_rows]

        formatted_rows = [
            [
                _format_cell_value(val, rowtype[idx] if idx < len(rowtype) else {})
                for idx, val in enumerate(row)
            ]
            for row in rows
        ]

        elapsed_ms = round((time.monotonic() - start) * 1000, 1)
        return {
            "ok": True,
            "query_id": data.get("queryId"),
            "database": data.get("finalDatabaseName", self.database),
            "schema": data.get("finalSchemaName", self.schema),
            "warehouse": data.get("finalWarehouseName", self.warehouse),
            "role": data.get("finalRoleName", self.role),
            "columns": columns,
            "rows": formatted_rows,
            "row_count": len(formatted_rows),
            "total_in_result": data.get("total", total_returned),
            "truncated": truncated,
            "elapsed_ms": elapsed_ms,
        }


def run_query(
    sql: str,
    role: str | None = None,
    warehouse: str | None = None,
    database: str | None = None,
    schema: str | None = None,
    max_rows: int = DEFAULT_ROW_LIMIT,
) -> dict[str, Any]:
    """Punto de entrada unificado para ejecutar un SELECT en Snowflake."""
    validated_sql = validate_select_only(sql)
    load_env()
    account = os.environ.get("SNOWFLAKE_ACCOUNT", "tccgtlh-vi07345")
    user = os.environ.get("SNOWFLAKE_USER", "AndresWhite")
    password = os.environ.get("SNOWFLAKE_PASSWORD", "")
    if not password:
        raise RuntimeError(
            "Falta SNOWFLAKE_PASSWORD en las variables de entorno o en el archivo .env."
        )

    eff_role = role or os.environ.get("SNOWFLAKE_ROLE", "ACCOUNTADMIN")
    eff_wh = warehouse or os.environ.get("SNOWFLAKE_WAREHOUSE", "WH_CONSULTA")
    eff_db = database or os.environ.get("SNOWFLAKE_DATABASE", "CAFE_ANDINO")
    eff_schema = schema or os.environ.get("SNOWFLAKE_SCHEMA", "ANALYTICS")
    eff_limit = max(1, min(int(max_rows), MAX_ROW_LIMIT))

    with SnowflakeHTTPClient(
        account=account,
        user=user,
        password=password,
        role=eff_role,
        warehouse=eff_wh,
        database=eff_db,
        schema=eff_schema,
    ) as client:
        return client.execute_select(validated_sql, max_rows=eff_limit)


def format_markdown_table(result: dict[str, Any]) -> str:
    columns = result["columns"]
    rows = result["rows"]
    if not columns:
        return "_La consulta no devolvió columnas._"
    if not rows:
        header = "| " + " | ".join(columns) + " |"
        sep = "| " + " | ".join("---" for _ in columns) + " |"
        return f"{header}\n{sep}\n\n_(0 filas encontradas)_"

    header = "| " + " | ".join(str(c) for c in columns) + " |"
    sep = "| " + " | ".join("---" for _ in columns) + " |"
    body_lines = []
    for row in rows:
        cells = [
            "NULL" if v is None else str(v).replace("|", "\\|").replace("\n", " ")
            for v in row
        ]
        body_lines.append("| " + " | ".join(cells) + " |")
    table = "\n".join([header, sep, *body_lines])
    meta = (
        f"\n\n_Filas mostradas: {result['row_count']} "
        f"(total reportado: {result['total_in_result']}) | "
        f"Warehouse: {result['warehouse']} | Rol: {result['role']} | "
        f"Tiempo: {result['elapsed_ms']} ms_"
    )
    if result.get("truncated"):
        meta += "\n_Nota: Resultados truncados al límite configurado._"
    return table + meta


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Ejecuta consultas SELECT de solo lectura directamente en Snowflake (Café Andino)."
    )
    parser.add_argument("sql", help="Consulta SELECT a ejecutar en Snowflake.")
    parser.add_argument("--role", help="Rol de Snowflake (por defecto: SNOWFLAKE_ROLE).")
    parser.add_argument("--warehouse", help="Warehouse de Snowflake (por defecto: WH_CONSULTA).")
    parser.add_argument("--database", help="Base de datos (por defecto: CAFE_ANDINO).")
    parser.add_argument("--schema", help="Esquema (por defecto: ANALYTICS).")
    parser.add_argument(
        "--limit",
        type=int,
        default=DEFAULT_ROW_LIMIT,
        help=f"Máximo de filas a mostrar (1-{MAX_ROW_LIMIT}, default {DEFAULT_ROW_LIMIT}).",
    )
    parser.add_argument(
        "--format",
        choices=("markdown", "json"),
        default="markdown",
        help="Formato de salida.",
    )
    args = parser.parse_args()

    try:
        result = run_query(
            sql=args.sql,
            role=args.role,
            warehouse=args.warehouse,
            database=args.database,
            schema=args.schema,
            max_rows=args.limit,
        )
    except Exception as exc:
        if args.format == "json":
            print(json.dumps({"ok": False, "error": str(exc)}, ensure_ascii=False))
        else:
            print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    if args.format == "json":
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(format_markdown_table(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
