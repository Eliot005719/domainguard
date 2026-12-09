"""Timezone-aware schedule evaluation with start-inclusive/end-exclusive windows."""
from datetime import datetime, timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
from .models import Schedule, ScheduleWindow, Weekday
class ScheduleEvaluator:
    @staticmethod
    def window_is_active(window: ScheduleWindow, local_dt: datetime) -> bool:
        current = local_dt.timetz().replace(tzinfo=None); today = Weekday(local_dt.weekday())
        if window.start < window.end: return today in window.weekdays and window.start <= current < window.end
        if current >= window.start: return today in window.weekdays
        return current < window.end and Weekday((local_dt.weekday() - 1) % 7) in window.weekdays
    @classmethod
    def is_active(cls, schedule: Schedule, instant: datetime) -> bool:
        if not schedule.enabled: return False
        if instant.tzinfo is None or instant.utcoffset() is None: raise ValueError("schedule evaluation requires timezone-aware datetime")
        try:
            tz = ZoneInfo(schedule.timezone)
        except ZoneInfoNotFoundError:
            if schedule.timezone.strip().upper() != "UTC":
                raise
            tz = timezone.utc
        local = instant.astimezone(tz)
        return any(cls.window_is_active(window, local) for window in schedule.windows)
