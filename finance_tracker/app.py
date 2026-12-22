"""The window: a sidebar on the left, and one page at a time on the right."""
from __future__ import annotations

import datetime
import sys
import tkinter as tk
from pathlib import Path
from tkinter import filedialog, messagebox, ttk

from . import importer, models, theme
from .charts import CategoryChart, MonthChart
from .storage import Ledger, StorageError

ASSETS = Path(__file__).resolve().parent.parent / "assets"
ALL_MONTHS = "All months"
ALL_TYPES = "All types"


class App(tk.Tk):
    def __init__(self, data_path):
        super().__init__()
        self.title("Personal Finance Tracker")
        width = min(1180, self.winfo_screenwidth() - 80)
        height = min(780, self.winfo_screenheight() - 120)
        self.geometry(f"{width}x{height}")
        self.minsize(900, 640)
        theme.apply(self)
        self.ledger = Ledger(data_path)

        self.images = {path.stem: tk.PhotoImage(file=str(path)) for path in ASSETS.glob("*.png")}
        self.iconphoto(True, self.images["window_icon"])

        self.columnconfigure(1, weight=1)
        self.rowconfigure(0, weight=1)
        self._build_sidebar()

        self.pages = {"transactions": TransactionsPage(self), "form": FormPage(self),
                      "summary": SummaryPage(self)}
        for page in self.pages.values():
            page.grid(row=0, column=1, sticky="nsew")
        self.show_page("transactions")

        shortcut = "Command" if sys.platform == "darwin" else "Control"
        self.bind(f"<{shortcut}-n>", lambda event: self.open_form())
        if self.ledger.warning:
            self.after(200, lambda: messagebox.showwarning(
                "Problem with saved data", self.ledger.warning))

    def _build_sidebar(self):
        sidebar = ttk.Frame(self, style="Card.TFrame", padding=(14, 22))
        sidebar.grid(row=0, column=0, sticky="ns")
        ttk.Label(sidebar, image=self.images["logo"], style="Card.TLabel").pack()
        ttk.Label(sidebar, text="Personal\nFinance Tracker", justify="center",
                  style="CardTitle.TLabel").pack(pady=(8, 24))
        self.nav = {}
        for name, text, icon, command in (
                ("transactions", "Transactions", "view",
                 lambda: self.show_page("transactions")),
                ("form", "Add transaction", "add", self.open_form),
                ("summary", "Summary", "summary", lambda: self.show_page("summary")),
                ("import", "Import file", "import", self.import_file)):
            button = ttk.Button(sidebar, text=f"  {text}", image=self.images[icon],
                                compound="left", style="Nav.TButton", command=command)
            button.pack(fill="x", pady=3)
            self.nav[name] = button
        ttk.Button(sidebar, text="Export CSV", command=self.export_file).pack(
            side="bottom", fill="x")

    def show_page(self, name):
        page = self.pages[name]
        editing = name == "form" and page.item_id is not None
        current = "transactions" if editing else name
        for key, button in self.nav.items():
            button.configure(style="Current.Nav.TButton" if key == current else "Nav.TButton")
        page.refresh()
        page.tkraise()
        page.focus_first()

    def open_form(self, item_id=None):
        self.pages["form"].load(item_id)
        self.show_page("form")

    def save(self, action, *args) -> bool:
        """Run a ledger change, and tell the user if it could not be saved."""
        try:
            action(*args)
            return True
        except StorageError as error:
            messagebox.showerror("Not saved", str(error))
            return False

    def months(self):
        return sorted({t.month for t in self.ledger.items.values()}, reverse=True)

    def import_file(self):
        path = filedialog.askopenfilename(
            title="Import transactions",
            filetypes=(("Text and CSV files", "*.txt *.csv"), ("All files", "*.*")))
        if not path:
            return
        try:
            new, skipped = importer.read_file(path)
        except OSError as error:
            messagebox.showerror("Import failed", str(error))
            return

        details = "\n".join(skipped[:10])
        if len(skipped) > 10:
            details += f"\n...and {len(skipped) - 10} more"
        if not new:
            messagebox.showerror("Nothing to import",
                                 details or "There are no transactions in that file.")
            return
        question = f"Add {len(new)} transaction(s)?"
        if skipped:
            question += f"\n\n{len(skipped)} line(s) will be skipped:\n{details}"
        if messagebox.askokcancel("Import transactions", question) \
                and self.save(self.ledger.add, *new):
            self.pages["transactions"].clear_filters()
            self.show_page("transactions")

    def export_file(self):
        if not self.ledger.items:
            messagebox.showinfo("Nothing to export", "Add a transaction first.")
            return
        path = filedialog.asksaveasfilename(
            title="Export all transactions", defaultextension=".csv",
            initialfile="transactions.csv", filetypes=(("CSV files", "*.csv"),))
        if not path:
            return
        rows = sorted(self.ledger.items.values(), key=lambda t: t.date)
        try:
            importer.export_csv(path, rows)
        except OSError as error:
            messagebox.showerror("Export failed", str(error))
        else:
            messagebox.showinfo("Exported", f"Saved {len(rows)} transaction(s).")


class Page(ttk.Frame):
    def __init__(self, app):
        super().__init__(app, padding=28)
        self.app = app

    def refresh(self):
        """Update the page with the latest data."""

    def focus_first(self):
        """Put the cursor somewhere useful."""

    def month_filter(self, parent):
        variable = tk.StringVar(value=ALL_MONTHS)
        box = ttk.Combobox(parent, textvariable=variable, state="readonly", width=12,
                           font=theme.FONT)
        box.bind("<<ComboboxSelected>>", lambda event: self.refresh())
        return variable, box

    def selected_month(self, variable, box) -> str:
        """Refresh the list of months and return the chosen one, or "" for all."""
        months = self.app.months()
        box.configure(values=[ALL_MONTHS, *months])
        if variable.get() not in months:
            variable.set(ALL_MONTHS)
        return "" if variable.get() == ALL_MONTHS else variable.get()


class TransactionsPage(Page):
    COLUMNS = {"date": "Date", "category": "Category", "type": "Type", "amount": "Amount"}

    def __init__(self, app):
        super().__init__(app)
        self.sort_column, self.descending = "date", True

        header = ttk.Frame(self)
        header.pack(fill="x")
        ttk.Label(header, text="Transactions", style="Title.TLabel").pack(side="left")
        self.delete_button = ttk.Button(header, text="Delete", command=self.delete)
        self.delete_button.pack(side="right")
        self.edit_button = ttk.Button(header, text="Edit", command=self.edit)
        self.edit_button.pack(side="right", padx=8)
        ttk.Button(header, text="Add", style="Accent.TButton",
                   command=app.open_form).pack(side="right")

        filters = ttk.Frame(self)
        filters.pack(fill="x", pady=18)
        ttk.Label(filters, text="Search").pack(side="left", padx=(0, 8))
        self.search = tk.StringVar()
        self.search_box = ttk.Entry(filters, textvariable=self.search, width=22, font=theme.FONT)
        self.search_box.pack(side="left")
        self.month, self.month_box = self.month_filter(filters)
        self.month_box.pack(side="left", padx=8)
        self.type = tk.StringVar(value=ALL_TYPES)
        type_box = ttk.Combobox(filters, textvariable=self.type, state="readonly", width=10,
                                font=theme.FONT,
                                values=(ALL_TYPES, *models.TYPES))
        type_box.bind("<<ComboboxSelected>>", lambda event: self.refresh())
        type_box.pack(side="left")
        ttk.Button(filters, text="Clear", command=self.clear_filters).pack(side="left", padx=8)

        self.status = ttk.Label(self, style="Muted.TLabel")
        self.status.pack(side="bottom", anchor="w", pady=(14, 0))

        table = ttk.Frame(self)
        table.pack(fill="both", expand=True)
        self.tree = ttk.Treeview(table, columns=tuple(self.COLUMNS), show="headings",
                                 selectmode="extended")
        scrollbar = ttk.Scrollbar(table, command=self.tree.yview)
        self.tree.configure(yscrollcommand=scrollbar.set)
        scrollbar.pack(side="right", fill="y")
        self.tree.pack(side="left", fill="both", expand=True)
        for column in self.COLUMNS:
            anchor = "e" if column == "amount" else "w"
            self.tree.column(column, anchor=anchor, width=160, minwidth=100)
            self.tree.heading(column, anchor=anchor, command=lambda c=column: self.sort_by(c))

        self.tree.bind("<<TreeviewSelect>>", lambda event: self.update_buttons())
        self.tree.bind("<Double-1>", self.double_click)
        self.tree.bind("<Return>", lambda event: self.edit())
        self.tree.bind("<Delete>", lambda event: self.delete())
        self.tree.bind("<BackSpace>", lambda event: self.delete())  # the Mac delete key
        self.search.trace_add("write", lambda *args: self.refresh())

    def refresh(self):
        month = self.selected_month(self.month, self.month_box)
        kind = "" if self.type.get() == ALL_TYPES else self.type.get()
        items = self.app.ledger.items
        shown = [(i, t) for i, t in items.items()
                 if models.matches(t, self.search.get(), month, kind)]
        shown.sort(key=lambda row: getattr(row[1], self.sort_column), reverse=self.descending)

        selected = set(self.tree.selection())
        self.tree.delete(*self.tree.get_children())
        for i, t in shown:
            self.tree.insert("", "end", iid=str(i),
                             values=(t.date, t.category, t.type, f"{t.amount:,.2f}"))
        self.tree.selection_set([str(i) for i, _ in shown if str(i) in selected])

        for column, text in self.COLUMNS.items():
            arrow = (" ▼" if self.descending else " ▲") if column == self.sort_column else ""
            self.tree.heading(column, text=text + arrow)

        if not items:
            self.status.configure(text="No transactions yet. Add one, or import a file.")
        else:
            income, expense, net = models.totals(t for _, t in shown)
            self.status.configure(text=f"{len(shown)} of {len(items)} shown     "
                                       f"Income {income:,.2f}     Expenses {expense:,.2f}     "
                                       f"Net {net:,.2f}")
        self.update_buttons()

    def focus_first(self):
        self.search_box.focus_set()

    def clear_filters(self):
        self.month.set(ALL_MONTHS)
        self.type.set(ALL_TYPES)
        self.search.set("")  # this also refreshes the table

    def sort_by(self, column):
        self.descending = not self.descending if column == self.sort_column else False
        self.sort_column = column
        self.refresh()

    def update_buttons(self):
        count = len(self.tree.selection())
        self.edit_button.configure(state="normal" if count == 1 else "disabled")
        self.delete_button.configure(state="normal" if count else "disabled")

    def double_click(self, event):
        if self.tree.identify_region(event.x, event.y) == "cell":
            self.edit()

    def edit(self):
        selected = self.tree.selection()
        if len(selected) == 1:
            self.app.open_form(int(selected[0]))

    def delete(self):
        selected = [int(i) for i in self.tree.selection()]
        if not selected:
            return
        if len(selected) == 1:
            t = self.app.ledger.items[selected[0]]
            question = f"Delete {t.category}, {t.amount:,.2f} on {t.date}?"
        else:
            question = f"Delete these {len(selected)} transactions?"
        if messagebox.askyesno("Delete", f"{question}\n\nThis can't be undone.",
                               icon="warning", default="no"):
            self.app.save(self.app.ledger.delete, selected)
            self.refresh()


class FormPage(Page):
    """One form for both adding and editing."""

    def __init__(self, app):
        super().__init__(app)
        self.item_id = None
        self.heading = ttk.Label(self, style="Title.TLabel")
        self.heading.pack(anchor="w", pady=(0, 22))

        form = ttk.Frame(self)
        form.pack(anchor="w")
        self.values = {name: tk.StringVar() for name in ("category", "amount", "type", "date")}
        self.category_box = ttk.Combobox(form, textvariable=self.values["category"],
                                         width=28, font=theme.FONT)
        date_row = ttk.Frame(form)
        date_box = ttk.Entry(date_row, textvariable=self.values["date"], width=16,
                             font=theme.FONT)
        date_box.pack(side="left", fill="x", expand=True)
        ttk.Button(date_row, text="Today", command=self.set_today).pack(side="left", padx=(8, 0))
        for row, (label, widget) in enumerate((
                ("Category", self.category_box),
                ("Amount", ttk.Entry(form, textvariable=self.values["amount"], width=30,
                                     font=theme.FONT)),
                ("Type", ttk.Combobox(form, textvariable=self.values["type"], width=28,
                                      state="readonly", font=theme.FONT,
                                      values=models.TYPES)),
                ("Date (YYYY-MM-DD)", date_row))):
            ttk.Label(form, text=label).grid(row=row, column=0, sticky="w", padx=(0, 24), pady=8)
            widget.grid(row=row, column=1, sticky="ew", pady=6)
        for widget in (*form.winfo_children(), date_box):
            widget.bind("<Return>", lambda event: self.submit())
            widget.bind("<Escape>", lambda event: app.show_page("transactions"))

        self.message = ttk.Label(self)
        self.message.pack(anchor="w", pady=14)
        buttons = ttk.Frame(self)
        buttons.pack(anchor="w")
        self.submit_button = ttk.Button(buttons, style="Accent.TButton", command=self.submit)
        self.submit_button.pack(side="left")
        ttk.Button(buttons, text="Back to transactions",
                   command=lambda: app.show_page("transactions")).pack(side="left", padx=8)

    def load(self, item_id=None):
        self.item_id = item_id
        editing = item_id is not None
        self.heading.configure(text="Edit transaction" if editing else "Add transaction")
        self.submit_button.configure(text="Save changes" if editing else "Add transaction")
        self.message.configure(text="")
        if editing:
            t = self.app.ledger.items[item_id]
            for name, value in (("category", t.category), ("amount", f"{t.amount:.2f}"),
                                ("type", t.type), ("date", t.date)):
                self.values[name].set(value)
        else:
            self.values["category"].set("")
            self.values["amount"].set("")
            self.values["type"].set(models.EXPENSE)
            self.set_today()

    def refresh(self):
        self.category_box.configure(
            values=sorted({t.category for t in self.app.ledger.items.values()}))

    def focus_first(self):
        self.category_box.focus_set()

    def set_today(self):
        self.values["date"].set(datetime.date.today().isoformat())

    def submit(self):
        fields = [self.values[name].get() for name in ("category", "amount", "type", "date")]
        try:
            transaction = models.make_transaction(*fields)
        except ValueError as error:
            self.message.configure(text=str(error), style="Error.TLabel")
            return
        if self.item_id is not None:
            if self.app.save(self.app.ledger.update, self.item_id, transaction):
                self.app.show_page("transactions")
        elif self.app.save(self.app.ledger.add, transaction):
            # Keep the type and date, which are often the same for the next one
            self.values["category"].set("")
            self.values["amount"].set("")
            self.message.configure(
                text=f"Added {transaction.category}, {transaction.amount:,.2f}",
                style="Muted.TLabel")
            self.refresh()
            self.focus_first()


class SummaryPage(Page):
    def __init__(self, app):
        super().__init__(app)
        header = ttk.Frame(self)
        header.pack(fill="x")
        ttk.Label(header, text="Summary", style="Title.TLabel").pack(side="left")
        self.month, self.month_box = self.month_filter(header)
        self.month_box.pack(side="right")

        tiles = ttk.Frame(self)
        tiles.pack(fill="x", pady=(18, 14))
        self.numbers = []
        for column, name in enumerate(("Income", "Expenses", "Net balance")):
            tiles.columnconfigure(column, weight=1, uniform="tiles")
            tile = ttk.Frame(tiles, style="Card.TFrame", padding=16)
            tile.grid(row=0, column=column, sticky="ew", padx=(0 if column == 0 else 14, 0))
            ttk.Label(tile, text=name, style="CardMuted.TLabel").pack(anchor="w")
            number = ttk.Label(tile, style="Number.TLabel")
            number.pack(anchor="w", pady=(4, 0))
            self.numbers.append(number)

        self.category_title, self.category_chart = self._card(CategoryChart)
        month_title, self.month_chart = self._card(MonthChart)
        month_title.configure(text="Income and expenses, last 12 months with transactions")

    def _card(self, chart_class):
        card = ttk.Frame(self, style="Card.TFrame", padding=16)
        card.pack(fill="both", expand=True, pady=(0, 14))
        title = ttk.Label(card, style="CardTitle.TLabel")
        title.pack(anchor="w", pady=(0, 10))
        chart = chart_class(card, height=130)  # both grow to share the spare space
        chart.pack(fill="both", expand=True)
        return title, chart

    def refresh(self):
        month = self.selected_month(self.month, self.month_box)
        everything = self.app.ledger.items.values()
        chosen = [t for t in everything if models.matches(t, month=month)]
        for label, value in zip(self.numbers, models.totals(chosen)):
            label.configure(text=f"{value:,.2f}")
        self.category_title.configure(
            text=f"Spending by category, {month or 'all months'}")
        self.category_chart.show(models.spending_by_category(chosen))
        self.month_chart.show(models.totals_by_month(everything)[-12:])

    def focus_first(self):
        self.month_box.focus_set()


def run(data_path):
    try:
        app = App(data_path)
    except StorageError as error:
        messagebox.showerror("Could not open your transactions", str(error))
        sys.exit(1)
    app.mainloop()
