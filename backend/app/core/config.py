import secrets
from functools import lru_cache

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Configuración de la API cargada desde variables de entorno o .env."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_env: str = "development"
    database_url: str = (
        "postgresql://usus_app_service:usus_app_dev_pass@localhost:5432/usus_db"
    )
    mongo_uri: str = (
        "mongodb://usus_mongo:usus_mongo_dev_pass@localhost:27017/?authSource=admin"
    )
    mongo_db: str = "usus_analytics"
    jwt_secret_key: str = Field(default_factory=lambda: secrets.token_urlsafe(32))
    phone_encryption_key: SecretStr | None = None
    jwt_algorithm: str = "HS256"
    jwt_expire_minutes: int = 120
    cors_origins: str = "*"
    charts_dir: str = "generated_charts"
    google_maps_api_key: str = ""


@lru_cache
def get_settings() -> Settings:
    return Settings()
