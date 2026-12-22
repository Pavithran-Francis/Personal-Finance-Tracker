"""Two small charts drawn on a Tkinter canvas, so there is nothing extra to install."""
from __future__ import annotations

import math
import tkinter as tk
from tkinter import font as tkfont

from . import theme


def nice_step(largest: float, ticks: int = 4) -> float:
    """A round gap between gridlines (1, 2 or 5 times a power of ten)."""
    rough = largest / ticks
    power = 10 ** math.floor(math.log10(rough))
    return next(m * power for m in (1, 2, 5, 10) if m * power >= rough * 0.999)


def compact(value: float) -> str:
    for size, suffix in ((1e9, "B"), (1e6, "M"), (1e3, "K")):
        if value >= size:
            return f"{value / size:g}{suffix}"
    return f"{value:g}"


class Chart(tk.Canvas):
    """Shared behaviour: redraw when resized, and show a tooltip on hover."""

    empty_text = "Nothing to show yet"

    def __init__(self, parent, height):
        super().__init__(parent, height=height, bg=theme.SURFACE, highlightthickness=0)
        self.data = []
        self.hit_areas = []  # (x1, y1, x2, y2, tooltip text)
        self.bind("<Configure>", lambda event: self.draw())
        self.bind("<Motion>", self._hover)
        self.bind("<Leave>", lambda event: self.delete("tooltip"))

    def show(self, data):
        self.data = data
        self.draw()

    def draw(self):
        self.delete("all")
        self.hit_areas = []
        width, height = self.winfo_width(), self.winfo_height()
        if width < 50 or height < 50:
            return
        if self.data:
            self.draw_data(width, height)
        else:
            self.text(width / 2, height / 2, self.empty_text)

    def draw_data(self, width, height):
        raise NotImplementedError

    def text(self, x, y, text, anchor="center", fill=theme.MUTED, **options):
        return self.create_text(x, y, text=text, anchor=anchor, fill=fill,
                                font=theme.SMALL, **options)

    def _hover(self, event):
        self.delete("tooltip")
        for x1, y1, x2, y2, text in self.hit_areas:
            if x1 <= event.x <= x2 and y1 <= event.y <= y2:
                label = self.text(event.x + 14, event.y - 10, text, "sw", theme.TEXT,
                                  tags="tooltip")
                left, top, right, bottom = self.bbox(label)
                dx = min(0, self.winfo_width() - right - 10)
                dy = max(0, 8 - top)
                self.move(label, dx, dy)
                box = self.create_rectangle(left + dx - 8, top + dy - 6, right + dx + 8,
                                            bottom + dy + 6, fill=theme.RAISED,
                                            outline=theme.BORDER, tags="tooltip")
                self.tag_lower(box, label)
                return


class CategoryChart(Chart):
    """Horizontal bars. Data is a list of (category, amount), biggest first."""

    empty_text = "No expenses to show"
    max_bars = 8

    def draw_data(self, width, height):
        rows = self.data
        if len(rows) > self.max_bars:
            rest = rows[self.max_bars - 1:]
            rows = rows[:self.max_bars - 1] + [
                (f"{len(rest)} others", sum(value for _, value in rest))]
        total = sum(value for _, value in rows)
        largest = max(value for _, value in rows)
        measure = tkfont.Font(font=theme.SMALL).measure
        left = min(170, max(measure(name) for name, _ in rows) + 14)
        right = width - max(measure(f"{value:,.2f}") for _, value in rows) - 14
        row_height = min(34, height / len(rows))
        half = min(8, row_height * 0.35)
        for i, (name, value) in enumerate(rows):
            middle = (i + 0.5) * row_height
            end = left + max(2, (right - left) * value / largest)
            label = name
            while measure(label) > left - 12 and len(label) > 2:
                label = label.rstrip("…")[:-1] + "…"
            self.text(left - 10, middle, label, "e", theme.TEXT)
            self.create_rectangle(left, middle - half, end, middle + half,
                                  fill=theme.BLUE, outline="")
            self.text(end + 8, middle, f"{value:,.2f}", "w")
            self.hit_areas.append((0, middle - row_height / 2, width, middle + row_height / 2,
                                   f"{name}\n{value:,.2f}  ({value / total:.0%} of spending)"))


class MonthChart(Chart):
    """Pairs of bars. Data is a list of (month, income, expenses), oldest first."""

    def draw_data(self, width, height):
        left, top, bottom = 52, 34, height - 26
        x = left
        for name, colour in (("Income", theme.BLUE), ("Expenses", theme.ORANGE)):
            self.create_rectangle(x, 6, x + 10, 16, fill=colour, outline="")
            label = self.text(x + 16, 11, name, "w")
            x = self.bbox(label)[2] + 18

        largest = max(max(income, expense) for _, income, expense in self.data)
        step = nice_step(largest)
        ceiling = step * math.ceil(largest / step - 1e-9)
        for i in range(round(ceiling / step) + 1):
            y = bottom - (bottom - top) * i * step / ceiling
            self.create_line(left, y, width, y, fill=theme.BORDER)
            self.text(left - 8, y, compact(i * step), "e")

        slot = (width - left) / len(self.data)
        bar = min(24, slot * 0.3)
        for i, (month, income, expense) in enumerate(self.data):
            middle = left + (i + 0.5) * slot
            for value, colour, x1 in ((income, theme.BLUE, middle - bar - 1),
                                      (expense, theme.ORANGE, middle + 1)):
                if value:
                    y = bottom - max(1, (bottom - top) * value / ceiling)
                    self.create_rectangle(x1, y, x1 + bar, bottom, fill=colour, outline="")
            self.text(middle, bottom + 14, month if slot > 60 else month[2:])
            self.hit_areas.append((
                middle - slot / 2, top, middle + slot / 2, height,
                f"{month}\nIncome  {income:,.2f}\nExpenses  {expense:,.2f}\n"
                f"Net  {income - expense:,.2f}"))
