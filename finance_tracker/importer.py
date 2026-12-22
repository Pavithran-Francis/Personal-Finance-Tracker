"""Reading transactions from text or CSV files, and exporting them to CSV."""
from __future__ import annotations

import csv
import re
from pathlib import Path

from .models import Transaction, make_transaction

HEADERS = ("Category", "Amount", "Transaction Type", "Date")
_HEADER_NAMES = {"category": "category", "amount": "amount", "date": "date",
                 "type": "type", "transaction type": "type"}


def _split(line: str) -> list[str]:
    """Split on commas, semicolons or tabs if there are any, otherwise on spaces."""
    delimiter = max(",;\t", key=line.count)
    if delimiter not in line:
        return line.split()
    fields = next(csv.reader([line], delimiter=delimiter, skipinitialspace=True))
    fields = [field.strip(" \t\"'[]{}") for field in fields]
    while fields and not fields[-1]:
        fields.pop()
    return fields


def _kind_of(field: str) -> str:
    if field.lower() in ("income", "expense"):
        return "type"
    if re.fullmatch(r"\d+([-/.])\d+\1\d+", field):
        return "date"
    if re.fullmatch(r"[+-]?[\d.,]*\d[\d.,]*", field):
        return "amount"
    return "category"


def _parse_row(line: str, header: list[str] | None) -> Transaction:
    fields = _split(line)
    if header:
        if len(fields) != len(header):
            raise ValueError(f"expected {len(header)} fields, found {len(fields)}")
        row = dict(zip(header, fields))
        return make_transaction(row["category"], row["amount"], row["type"], row["date"])

    # No header: work out what each field is, so they can be in any order
    found = {"category": [], "amount": [], "type": [], "date": []}
    for field in fields:
        found[_kind_of(field)].append(field)
    if not any(delimiter in line for delimiter in ",;\t"):
        found["category"] = [" ".join(found["category"])]  # "Eating Out" was split on its space
    for name, values in found.items():
        if not any(values):
            raise ValueError(f"no {name} found")
        if len(values) > 1:
            raise ValueError(f"more than one {name}: {', '.join(values)}")
    return make_transaction(*(found[name][0] for name in ("category", "amount", "type", "date")))


def parse_text(text: str) -> tuple[list[Transaction], list[str]]:
    """Return (transactions, skipped), with one transaction per line."""
    transactions, skipped = [], []
    header, first = None, True
    for number, line in enumerate(text.splitlines(), start=1):
        if not line.strip():
            continue
        try:
            if first:
                first = False
                names = [_HEADER_NAMES.get(field.lower(), "") for field in _split(line)]
                if {"category", "amount", "type", "date"} <= set(names):
                    header = names
                    continue
            transactions.append(_parse_row(line, header))
        except (ValueError, csv.Error) as error:
            skipped.append(f"Line {number}: {error}")
    return transactions, skipped


def read_file(path) -> tuple[list[Transaction], list[str]]:
    raw = Path(path).read_bytes()
    try:
        text = raw.decode("utf-8-sig")
    except UnicodeDecodeError:
        text = raw.decode("cp1252", errors="replace")  # older Excel exports
    return parse_text(text)


def export_csv(path, transactions) -> None:
    with open(path, "w", newline="", encoding="utf-8-sig") as file:
        writer = csv.writer(file)
        writer.writerow(HEADERS)
        for t in transactions:
            writer.writerow((t.category, f"{t.amount:.2f}", t.type, t.date))
