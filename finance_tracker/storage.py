"""Loading and saving. The JSON layout is the same as in the original version:

    {"Groceries": [{"Amount": 10.0, "Transaction Type": "Expense", "Date": "2024-04-01"}]}
"""
from __future__ import annotations

import datetime
import json
import os
import shutil
import tempfile
from pathlib import Path

from .models import Transaction, make_transaction


class StorageError(Exception):
    """The data file could not be read or written."""


def _backup_path(path: Path) -> Path:
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    return path.with_name(f"{path.stem}.backup-{stamp}{path.suffix}")


def _decode(data) -> tuple[list[Transaction], list[str]]:
    if not isinstance(data, dict):
        raise ValueError("unexpected layout")
    transactions, problems = [], []
    for category, records in data.items():
        for record in records if isinstance(records, list) else [records]:
            try:
                transactions.append(make_transaction(
                    category, record["Amount"], record["Transaction Type"], record["Date"]))
            except (KeyError, TypeError):
                problems.append(f"{category}: a field is missing")
            except ValueError as error:
                problems.append(f"{category}: {error}")
    return transactions, problems


def load(path) -> tuple[list[Transaction], str]:
    """Return (transactions, warning). The warning is empty if all went well.

    If anything in the file can't be used, the original is backed up before
    the app gets a chance to overwrite it.
    """
    path = Path(path)
    try:
        raw = path.read_bytes()
    except FileNotFoundError:
        return [], ""
    except OSError as error:
        raise StorageError(f"Could not read {path}:\n{error}") from error
    if not raw.strip():  # the original version created empty files on first run
        return [], ""

    try:
        transactions, problems = _decode(json.loads(raw.decode("utf-8")))
    except (ValueError, RecursionError):
        transactions, problems = [], None
    if problems == []:
        return transactions, ""

    backup = _backup_path(path)
    try:
        shutil.copy2(path, backup)
    except OSError as error:
        raise StorageError(
            f"{path.name} is damaged and could not be backed up, "
            f"so it has been left alone:\n{error}") from error
    save(path, transactions)

    if problems is None:
        return [], (f"{path.name} could not be read, so you are starting with an empty "
                    f"list.\n\nThe old file was kept as:\n{backup.name}")
    shown = "\n".join(problems[:5])
    if len(problems) > 5:
        shown += f"\n...and {len(problems) - 5} more"
    return transactions, (f"{len(problems)} saved transaction(s) were invalid and were "
                          f"left out:\n{shown}\n\nThe old file was kept as:\n{backup.name}")


def save(path, transactions) -> None:
    """Write to a temporary file, then swap it in, so a crash can't leave half a file."""
    path = Path(path)
    data = {}
    for t in transactions:
        data.setdefault(t.category, []).append(
            {"Amount": t.amount, "Transaction Type": t.type, "Date": t.date})
    temp_name = None
    try:
        with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=path.parent,
                                         prefix=".pft-", delete=False) as file:
            temp_name = file.name
            json.dump(data, file, indent=4, ensure_ascii=False)
            file.flush()
            os.fsync(file.fileno())
        os.replace(temp_name, path)
    except OSError as error:
        if temp_name and os.path.exists(temp_name):
            os.unlink(temp_name)
        raise StorageError(f"Could not save to {path}:\n{error}") from error


class Ledger:
    """The transactions in memory, saved to disk on every change.

    Each one gets an id for the session, so the table can be sorted or filtered
    without losing track of which row is which.
    """

    def __init__(self, path):
        self.path = Path(path)
        loaded, self.warning = load(self.path)
        self.items = dict(enumerate(loaded))
        self._next_id = len(loaded)

    def _commit(self, items) -> None:
        save(self.path, items.values())  # if this fails, memory still matches the disk
        self.items = items

    def add(self, *new: Transaction) -> None:
        items = {**self.items, **dict(enumerate(new, self._next_id))}
        self._commit(items)
        self._next_id += len(new)

    def update(self, item_id: int, transaction: Transaction) -> None:
        if item_id not in self.items:
            raise KeyError(item_id)
        self._commit({**self.items, item_id: transaction})

    def delete(self, ids) -> None:
        ids = set(ids)
        self._commit({i: t for i, t in self.items.items() if i not in ids})
