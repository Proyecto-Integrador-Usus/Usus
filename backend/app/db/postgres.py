from collections.abc import Iterator
from contextlib import contextmanager

import psycopg
from psycopg.rows import dict_row

from app.core.exceptions import ConflictError, DatabaseError, UsusError


class PostgresDatabase:
    """Administrador de conexiones DB-API 2.0 (psycopg) con transacciones explícitas."""

    def __init__(self, dsn: str) -> None:
        self._dsn = dsn

    @contextmanager
    def transaction(self) -> Iterator[psycopg.Cursor]:
        conn: psycopg.Connection | None = None
        try:
            conn = psycopg.connect(self._dsn, row_factory=dict_row)
            with conn.cursor() as cur:
                yield cur
            conn.commit()
        except UsusError:
            if conn is not None:
                conn.rollback()
            raise
        except psycopg.errors.UniqueViolation as exc:
            if conn is not None:
                conn.rollback()
            raise ConflictError(
                "El registro ya existe (conflicto de unicidad)"
            ) from exc
        except psycopg.errors.RaiseException as exc:
            if conn is not None:
                conn.rollback()
            raise ConflictError(str(exc).splitlines()[0]) from exc
        except psycopg.Error as exc:
            if conn is not None:
                conn.rollback()
            raise DatabaseError(f"Error en base de datos PostgreSQL: {exc}") from exc
        finally:
            if conn is not None:
                conn.close()
