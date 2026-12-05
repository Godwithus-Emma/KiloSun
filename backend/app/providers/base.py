from abc import ABC, abstractmethod
from typing import Any


class WeatherProvider(ABC):
    name: str
    capabilities: frozenset[str]

    @abstractmethod
    async def get_forecast(self, latitude: float, longitude: float, timezone: str) -> dict[str, Any]:
        """Return provider-native current, hourly and daily forecast data."""

