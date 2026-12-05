from datetime import datetime
from typing import Any

from pydantic import BaseModel


class WeatherProvenance(BaseModel):
    provider: str
    product: str
    category: str
    classification: str
    retrieved_at: datetime
    retrieved_local: str
    timezone: str
    attribution: str


class ProviderStatus(BaseModel):
    name: str
    status: str
    detail: str | None = None


class WeatherSnapshot(BaseModel):
    location: dict[str, Any]
    current: dict[str, Any]
    hourly: list[dict[str, Any]]
    daily: list[dict[str, Any]]
    provenance: WeatherProvenance
    provider_status: ProviderStatus


class WeatherHistoryRecord(BaseModel):
    provider: str
    product: str
    category: str
    period: str
    timezone: str
    retrieved_at: datetime
    valid_at: datetime
    valid_at_local: str
    quality_status: str
    values: dict[str, Any]


class WeatherHistoryResponse(BaseModel):
    location: dict[str, Any]
    records: list[WeatherHistoryRecord]
    provenance: WeatherProvenance
    provider_status: ProviderStatus

