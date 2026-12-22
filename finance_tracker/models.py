"""Transactions, the rules they must follow, and the sums made from them.

Nothing in here touches the screen or the disk, which keeps it easy to test.
"""
from __future__ import annotations

import datetime
import math
import re
import string
from dataclasses import dataclass

INCOME = "Income"
EXPENSE = "Expense"
TYPES = (INCOME, EXPENSE)

MIN_YEAR, MAX_YEAR = 1900, 2100

# Commas are only accepted as thousands separators, so "1,5" is not read as 15
_AMOUNT = re.compile(r"(\d+|\d{1,3}(,\d{3})+)(\.\d*)?|\.\d+")
_DATE = re.compile(r"(\d{4})([-/.])(\d{1,2})\2(\d{1,2})")


@dataclass(frozen=True)
class Transaction:
    category: str
    amount: float
    type: str
    date: str  # YYYY-MM-DD, so sorting the text also sorts by date

    @property
    def month(self) -> str:
        return self.date[:7]


def parse_category(text) -> str:
    category = string.capwords(str(text))
    if not category:
        raise ValueError("Category is required")
    return category


def parse_amount(text) -> float:
    text = str(text).strip()
    if text.startswith("-"):
        raise ValueError(f"Amount must be greater than zero, not {text}")
    if not _AMOUNT.fullmatch(text, 1 if text.startswith("+") else 0):
        raise ValueError(f"Amount must be a number, not '{text}'")
    amount = round(float(text.replace(",", "")), 2)
    if amount <= 0:
        raise ValueError("Amount must be greater than zero")
    if not math.isfinite(amount) or amount >= 1e12:
        raise ValueError("Amount is too large")
    return amount


def parse_type(text) -> str:
    kind = str(text).strip().title()
    if kind not in TYPES:
        raise ValueError(f"Type must be Income or Expense, not '{text}'")
    return kind


def parse_date(text) -> str:
    match = _DATE.fullmatch(str(text).strip())
    if not match:
        raise ValueError(f"Date must look like YYYY-MM-DD, not '{text}'")
    try:
        date = datetime.date(int(match[1]), int(match[3]), int(match[4]))
    except ValueError:
        raise ValueError(f"{text} is not a real date") from None
    if not MIN_YEAR <= date.year <= MAX_YEAR:
        raise ValueError(f"Year must be between {MIN_YEAR} and {MAX_YEAR}")
    return date.isoformat()


def make_transaction(category, amount, kind, date) -> Transaction:
    """Build a transaction from raw input. Raises ValueError saying what is wrong."""
    return Transaction(parse_category(category), parse_amount(amount),
                       parse_type(kind), parse_date(date))


def totals(transactions) -> tuple[float, float, float]:
    """Return (income, expenses, net balance)."""
    transactions = list(transactions)
    income = round(sum(t.amount for t in transactions if t.type == INCOME), 2)
    expense = round(sum(t.amount for t in transactions if t.type == EXPENSE), 2)
    return income, expense, round(income - expense, 2)


def spending_by_category(transactions) -> list[tuple[str, float]]:
    """Return (category, spent) pairs, biggest first."""
    spent = {}
    for t in transactions:
        if t.type == EXPENSE:
            spent[t.category] = spent.get(t.category, 0) + t.amount
    return sorted(((c, round(v, 2)) for c, v in spent.items()),
                  key=lambda pair: (-pair[1], pair[0]))


def totals_by_month(transactions) -> list[tuple[str, float, float]]:
    """Return (month, income, expenses) for each month with transactions, oldest first."""
    months = {}
    for t in transactions:
        months.setdefault(t.month, []).append(t)
    return [(month, *totals(months[month])[:2]) for month in sorted(months)]


def matches(t: Transaction, search="", month="", kind="") -> bool:
    """True if a transaction passes the filters. An empty filter lets everything through."""
    if month and t.month != month:
        return False
    if kind and t.type != kind:
        return False
    search = search.strip().lower()
    fields = (t.category, f"{t.amount:.2f}", f"{t.amount:,.2f}", t.type, t.date)
    return any(search in field.lower() for field in fields)
