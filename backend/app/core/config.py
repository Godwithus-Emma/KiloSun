from functools import lru_cache
import os
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

REPOSITORY_ENV_FILE = Path(__file__).resolve().parents[3] / ".env"


class Settings(BaseSettings):
    app_env: str = "development"
    app_name: str = "Weather Intelligence"
    api_v1_prefix: str = "/api/v1"
    database_url: str = "sqlite:///./weather.db"
    default_timezone: str = "Africa/Lagos"
    cors_origins: str = "http://localhost:3000,http://localhost:5000,http://localhost:8080,http://localhost:8081,http://localhost:8082"
    awc_metar_enabled: bool = True
    nimet_api_key: str | None = None

    model_config = SettingsConfigDict(env_file=REPOSITORY_ENV_FILE, extra="ignore")

    @property
    def allowed_origins(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]

    @property
    def sqlalchemy_database_url(self) -> str:
        if os.getenv("IS_PULL_REQUEST", "").lower() == "true":
            return "sqlite:///./preview.db"
        if self.database_url.startswith("postgres://"):
            return self.database_url.replace("postgres://", "postgresql+psycopg://", 1)
        if self.database_url.startswith("postgresql://"):
            return self.database_url.replace("postgresql://", "postgresql+psycopg://", 1)
        return self.database_url


@lru_cache
def get_settings() -> Settings:
    return Settings()

