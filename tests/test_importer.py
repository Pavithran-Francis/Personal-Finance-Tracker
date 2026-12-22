from pathlib import Path

from finance_tracker.importer import export_csv, parse_text, read_file
from finance_tracker.models import Transaction

SAMPLE = Path(__file__).parent.parent / "sample_data" / "sample_transactions.txt"


def test_sample_file():
    transactions, skipped = read_file(SAMPLE)
    lines = [line for line in SAMPLE.read_text().splitlines() if line.strip()]
    assert len(transactions) == len(lines)
    assert skipped == []


def test_fields_can_be_in_any_order():
    expected = [Transaction("Eating Out", 20.0, "Expense", "2024-04-01")]
    for line in ("20, Eating Out, 2024-04-01, expense",
                 "Expense; 2024/04/01; eating out; 20.00",
                 "20 Eating Out 2024-04-01 expense"):
        assert parse_text(line) == (expected, [])


def test_a_bad_row_does_not_block_the_rows_after_it():
    transactions, skipped = parse_text("\n".join([
        "10, Food, 2024-01-01, expense",
        "-5, Food, 2024-01-01, expense",
        "10, Food, 2024-13-45, expense",
        "10, Food, expense",
        "10, 20, Food, 2024-01-01, expense",
        "30, Rent, 2024-01-02, expense"]))
    assert [t.amount for t in transactions] == [10, 30]
    assert [reason.split(":")[0] for reason in skipped] == [
        "Line 2", "Line 3", "Line 4", "Line 5"]


def test_export_can_be_imported_again(tmp_path):
    rows = [Transaction("Income", 1200.5, "Income", "2024-01-01"),
            Transaction("Café, Bar", 3.0, "Expense", "2024-01-02"),
            Transaction("123", 4.0, "Expense", "2024-01-03")]
    export_csv(tmp_path / "out.csv", rows)
    assert read_file(tmp_path / "out.csv") == (rows, [])
