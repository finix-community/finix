"""Finit extensions on top of upstream test_driver QMPSession"""

import datetime as dt
import time
from collections import deque
from collections.abc import Callable, Iterator
from pathlib import Path
from queue import Empty
from typing import Any, cast

from test_driver.machine.qmp import QMPAPIError, QMPSession

__all__ = ["FinitQMPSession", "QMPAPIError"]


class FinitQMPSession(QMPSession):
    _send_deadline: float | None = None

    def __init__(self, *args: Any, **kwargs: Any) -> None:
        self._held_events: deque[dict[str, Any]] = deque()
        super().__init__(*args, **kwargs)

    @classmethod
    def from_path(cls, path: Path) -> "FinitQMPSession":
        return cast("FinitQMPSession", super().from_path(path))

    def _wait_for_socket_data(self, timeout: float | None = None) -> None:
        deadline = self._send_deadline
        if deadline is None:
            return super()._wait_for_socket_data(timeout)
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("Timed out waiting for QMP result")
        if timeout is not None:
            remaining = min(remaining, timeout)
        return super()._wait_for_socket_data(remaining)

    def send(
        self,
        cmd: str,
        args: dict[str, Any] | None = None,
        timeout: dt.timedelta = dt.timedelta(seconds=30),
    ) -> dict[str, Any]:
        previous = self._send_deadline
        self._send_deadline = time.monotonic() + timeout.total_seconds()
        try:
            return super().send(cmd, args or {})
        finally:
            self._send_deadline = previous

    def wait_for_event(
        self,
        timeout: dt.timedelta = dt.timedelta(seconds=10),
        event_filter: Callable[[dict[str, Any]], bool] | None = None,
    ) -> dict[str, Any]:
        deadline = time.monotonic() + timeout.total_seconds()
        while True:
            for index, event in enumerate(self._held_events):
                if event_filter is None or event_filter(event):
                    del self._held_events[index]
                    return event
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError("Timed out waiting for QMP event")
            event = super().wait_for_event(timeout=dt.timedelta(seconds=remaining))
            if event_filter is None or event_filter(event):
                return event
            self._held_events.append(event)

    def events(
        self, timeout: dt.timedelta = dt.timedelta(seconds=10)
    ) -> Iterator[dict[str, Any]]:
        while self._held_events:
            yield self._held_events.popleft()
        yield from super().events(timeout=timeout)

    def discard_events(self, event_filter: Callable[[dict[str, Any]], bool]) -> None:
        while self.read_pending_messages():
            pass
        kept: deque[dict[str, Any]] = deque(
            event for event in self._held_events if not event_filter(event)
        )
        self._held_events.clear()
        kept_pending: list[dict[str, Any]] = []
        while True:
            try:
                event = self.pending_events.get_nowait()
            except Empty:
                break
            if not event_filter(event):
                kept_pending.append(event)
        for event in kept_pending:
            self.pending_events.put(event)
        self._held_events = kept
