import pytest

from finance_tracker import models
from finance_tracker.models import Transaction, make_transaction


@pytest.mark.parametrize("text, expected", [
    ("10", 10), ("10.505", 10.51), ("1,200.50", 1200.5), (".5", 0.5), ("+3", 3), (99.0, 99)])
def test_valid_amounts(text, expected):
    assert models.parse_amount(text) == pytest.approx(expected, abs=0.011)


@pytest.mark.parametrize("text", [
    "", "abc", "nan", "inf", "0", "0.001", "-5", "1,5", "1e5", "1" * 400])
def test_invalid_amounts(text):
    with pytest.raises(ValueError):
        models.parse_amount(text)


def test_dates_are_normalised():
    assert models.parse_date("2024/4/1") == "2024-04-01"
    assert models.parse_date("2024-02-29") == "2024-02-29"


@pytest.mark.parametrize("text", [
    "", "2024-13-45", "2023-02-29", "15-04-2024", "2024-04/01", "1899-01-01", "2101-01-01"])
def test_invalid_dates(text):
    with pytest.raises(ValueError):
        models.parse_date(text)


def test_category_is_tidied_and_type_is_checked():
    assert make_transaction("  eating   out ", "5", "expense", "2024-01-01") == \
        Transaction("Eating Out", 5.0, "Expense", "2024-01-01")
    with pytest.raises(ValueError):
        make_transaction(" ", "5", "Expense", "2024-01-01")
    with pytest.raises(ValueError):
        make_transaction("Food", "5", "Gift", "2024-01-01")


ROWS = [
    Transaction("Food", 0.1, "Expense", "2024-01-05"),
    Transaction("Food", 0.2, "Expense", "2024-02-05"),
    Transaction("Rent", 5.0, "Expense", "2024-02-01"),
    Transaction("Salary", 10.0, "Income", "2024-02-01"),
]


def test_summaries():
    assert models.totals(ROWS[:2]) == (0, 0.3, -0.3)  # not 0.30000000000000004
    assert models.spending_by_category(ROWS) == [("Rent", 5.0), ("Food", 0.3)]
    assert models.totals_by_month(ROWS) == [("2024-01", 0, 0.1), ("2024-02", 10.0, 5.2)]


def test_filters():
    assert [t for t in ROWS if models.matches(t, "oo", "2024-02", "Expense")] == [ROWS[1]]
    assert all(models.matches(t) for t in ROWS)
