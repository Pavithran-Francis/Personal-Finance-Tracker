import json

import pytest

from finance_tracker import storage
from finance_tracker.models import Transaction
from finance_tracker.storage import Ledger, StorageError

FOOD = Transaction("Food", 5.0, "Expense", "2024-01-01")
RENT = Transaction("Rent", 100.0, "Expense", "2024-01-02")
GIFT = Transaction("Gift", 20.0, "Income", "2024-01-03")


@pytest.fixture
def path(tmp_path):
    return tmp_path / "data.json"


def test_loads_files_from_the_original_version(path):
    path.write_text(json.dumps({"Rent": [
        {"Amount": 100.0, "Transaction Type": "Expense", "Date": "2024-01-02",
         "Category": "Rent"}]}))  # the old bulk import also stored the category
    assert storage.load(path) == ([RENT], "")


@pytest.mark.parametrize("content", [None, ""])
def test_missing_or_empty_file_is_a_fresh_start(path, content):
    if content is not None:
        path.write_text(content)
    assert storage.load(path) == ([], "")


@pytest.mark.parametrize("content", [b"{broken", b"[1, 2]", b"\xff\xfe"])
def test_damaged_file_is_backed_up(path, content):
    path.write_bytes(content)
    transactions, warning = storage.load(path)
    assert transactions == [] and warning
    backups = list(path.parent.glob("*.backup-*"))
    assert [backup.read_bytes() for backup in backups] == [content]


def test_invalid_records_are_backed_up_and_the_rest_kept(path):
    path.write_text(json.dumps({
        "Rent": [{"Amount": 100.0, "Transaction Type": "Expense", "Date": "2024-01-02"}],
        "Food": [{"Amount": 5, "Transaction Type": "Expense", "Date": "2024-13-45"}, {}]}))
    transactions, warning = storage.load(path)
    assert transactions == [RENT]
    assert "2 saved transaction(s)" in warning
    assert len(list(path.parent.glob("*.backup-*"))) == 1
    assert storage.load(path) == ([RENT], "")  # no second warning


def test_changes_are_saved(path):
    ledger = Ledger(path)
    ledger.add(FOOD, RENT)
    ledger.add(GIFT)
    ledger.delete([0])
    assert list(Ledger(path).items.values()) == [RENT, GIFT]


def test_moving_to_an_existing_category(path):
    """The original version reported success here but changed nothing."""
    ledger = Ledger(path)
    ledger.add(FOOD, RENT)
    moved = Transaction("Rent", 5.0, "Expense", "2024-01-01")
    ledger.update(0, moved)
    assert sorted(Ledger(path).items.values(), key=lambda t: t.amount) == [moved, RENT]


def test_failed_save_changes_nothing(path, monkeypatch):
    ledger = Ledger(path)
    ledger.add(FOOD)
    before = path.read_bytes()

    def fail(*args):
        raise OSError("disk full")
    monkeypatch.setattr(storage.os, "replace", fail)
    with pytest.raises(StorageError):
        ledger.add(RENT)
    assert list(ledger.items.values()) == [FOOD]
    assert path.read_bytes() == before
    assert [p.name for p in path.parent.iterdir()] == ["data.json"]
